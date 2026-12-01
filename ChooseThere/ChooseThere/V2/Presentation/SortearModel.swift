//
//  SortearModel.swift
//  ChooseThere V2
//
//  State of the choosing screen: cravings, candidates and the round in progress.
//

import Observation
import OSLog

@MainActor
@Observable
final class SortearModel {
  enum Load: Equatable {
    case loading, ready, failed
  }

  private(set) var load = Load.loading
  private(set) var marks: [Cuisine: CravingState] = [:]
  var showsMore = false
  /// The round being shown; while there is one, another cannot start.
  private(set) var round: DrawRound?
  private(set) var error: String?

  /// Shuffled once per launch, so names keep their order on the board.
  private var allPlaces: [SavedPlace] = []
  private var isDrawing = false
  private var locationFailed = false
  @ObservationIgnored private var askedPermission = false
  @ObservationIgnored private var shuffle: any RandomNumberGenerator

  @ObservationIgnored private let places: any PlacesProviding
  @ObservationIgnored private let drawing: any DrawServing
  @ObservationIgnored private let location: any LocationProviding
  @ObservationIgnored private let settings: any SettingsStoring

  init(
    places: any PlacesProviding,
    draw: any DrawServing,
    location: any LocationProviding,
    settings: any SettingsStoring,
    shuffle: any RandomNumberGenerator = SystemRandomNumberGenerator()
  ) {
    self.places = places
    drawing = draw
    self.location = location
    self.settings = settings
    self.shuffle = shuffle
  }

  // MARK: - Opening

  /// Loads the catalog if needed, then asks for the location without waiting on it to
  /// enable the screen (F1).
  func start() async {
    if load != .ready {
      await loadPlaces()
    }
    if !askedPermission {
      askedPermission = true
      location.requestPermission()
    }
    await refreshLocation()
  }

  func refreshLocation() async {
    guard location.authorization == .authorized else { return }
    locationFailed = await location.position() == nil
  }

  private func loadPlaces() async {
    load = .loading
    error = nil
    do throws(DataStoreError) {
      try await places.loadCatalogIfNeeded()
      var loaded = try places.all()
      shuffleInPlace(&loaded)
      allPlaces = loaded
      load = .ready
    } catch {
      load = .failed
      self.error = "Não deu para carregar os lugares."
    }
  }

  private func shuffleInPlace(_ list: inout [SavedPlace]) {
    var index = list.count - 1
    while index > 0 {
      list.swapAt(index, Int(shuffle.next() % UInt64(index + 1)))
      index -= 1
    }
  }

  // MARK: - Choosing

  var distance: DistanceLimit { settings.current.lastDistance }

  var filters: DrawFilters { DrawFilters(marks: marks, distance: distance) }

  /// In board order.
  var candidates: [SavedPlace] {
    DrawRules.candidates(from: allPlaces, filters: filters, position: location.lastKnownPosition)
  }

  var count: Int { candidates.count }

  var emptyReason: String? {
    guard load == .ready, candidates.isEmpty else { return nil }
    guard allPlaces.contains(where: { !$0.archived }) else { return "Sua lista está vazia." }
    return DrawRules.emptyReason(
      places: allPlaces, filters: filters, position: location.lastKnownPosition)
  }

  var locationNotice: String? {
    let missing =
      location.authorization == .denied
      || (locationFailed && location.lastKnownPosition == nil)
    return missing ? "Sem localização, sorteamos sem distância." : nil
  }

  /// The eight most used cravings; the other two are behind "Mais" unless marked.
  var visibleCravings: [Cuisine] {
    Cuisine.allCases
      .sorted { $0.sortOrder < $1.sortOrder }
      .filter { showsMore || $0.sortOrder < 8 || marks[$0] != nil }
  }

  func state(of cuisine: Cuisine) -> CravingState {
    marks[cuisine] ?? .neutral
  }

  func toggle(_ cuisine: Cuisine) {
    let next = state(of: cuisine).next
    marks[cuisine] = next == .neutral ? nil : next
  }

  // MARK: - Drawing

  var canDraw: Bool {
    load == .ready && round == nil && !isDrawing && !candidates.isEmpty
  }

  func draw() async {
    guard canDraw else { return }
    isDrawing = true
    defer { isDrawing = false }
    error = nil
    do throws(DrawError) {
      round = try await drawing.startRound(filters)
    } catch {
      AppLog.draw.error("draw failed: \(String(describing: error), privacy: .public)")
      self.error = "Não deu para sortear. Tente de novo."
    }
  }

  func finishRound() {
    round = nil
  }
}
