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
  /// While the visits cannot be read there is no draw: never without their rules
  /// (NFR9.11).
  private(set) var visitsError: String?

  /// The visits as last read; `nil` before the first read and after a failed one.
  private var history: VisitDigest?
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
  @ObservationIgnored private let visits: any VisitRecording

  init(
    places: any PlacesProviding,
    draw: any DrawServing,
    location: any LocationProviding,
    settings: any SettingsStoring,
    visits: any VisitRecording,
    shuffle: any RandomNumberGenerator = SystemRandomNumberGenerator()
  ) {
    self.places = places
    drawing = draw
    self.location = location
    self.settings = settings
    self.visits = visits
    self.shuffle = shuffle
  }

  // MARK: - Opening

  /// Loads the catalog if needed, then asks for the location without waiting on it to
  /// enable the screen (F1).
  func start() async {
    if load != .ready {
      await loadPlaces()
    }
    if load == .ready {
      reloadVisits()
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

  /// Places added, edited or removed on other tabs: the board keeps the order it had for
  /// the ones it knew, and the new ones go to the end, shuffled. A failed read changes
  /// nothing.
  func refreshPlaces() {
    guard load == .ready, let current = try? places.all() else { return }
    let byId = Dictionary(current.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let known = Set(allPlaces.map(\.id))
    var ordered = allPlaces.compactMap { byId[$0.id] }
    var added = current.filter { !known.contains($0.id) }
    shuffleInPlace(&added)
    ordered.append(contentsOf: added)
    allPlaces = ordered
  }

  private func shuffleInPlace(_ list: inout [SavedPlace]) {
    var index = list.count - 1
    while index > 0 {
      list.swapAt(index, Int(shuffle.next() % UInt64(index + 1)))
      index -= 1
    }
  }

  // MARK: - Choosing

  /// The settings live in storage that does not notify; this number changes with each of
  /// the three below, so the screen reading them is told.
  private var contextRevision = 0

  var distance: DistanceLimit {
    _ = contextRevision
    return settings.current.lastDistance
  }
  var source: PlaceSource {
    _ = contextRevision
    return settings.current.lastSource
  }
  var company: CompanyMode {
    _ = contextRevision
    return settings.current.lastCompany
  }

  var filters: DrawFilters { DrawFilters(marks: marks, distance: distance, source: source) }

  /// Distance and "Perto de mim" need the position (BR12.3).
  var locationAllowed: Bool { location.authorization == .authorized }
  var canChooseDistance: Bool { locationAllowed }
  var canChooseNearby: Bool { locationAllowed }

  /// The count is about the person's list only (BR11.5).
  var showsCounter: Bool { source == .myList }

  /// Remembered for the next time (BR11.4).
  func setSource(_ source: PlaceSource) {
    settings.update { $0.lastSource = source }
    contextRevision += 1
    searchState = nil
  }

  func setDistance(_ distance: DistanceLimit) {
    settings.update { $0.lastDistance = distance }
    contextRevision += 1
  }

  func setCompany(_ company: CompanyMode) {
    settings.update { $0.lastCompany = company }
    contextRevision += 1
  }

  /// Read when the screen appears, comes back to the front or a round closes, so a new
  /// or edited visit counts (NFR9.13).
  func reloadVisits() {
    do throws(DataStoreError) {
      history = VisitDigest(try visits.visits(), calendar: .current)
      visitsError = nil
    } catch {
      history = nil
      visitsError = "Não deu para ler suas visitas."
      AppLog.draw.error("visits read failed: \(String(describing: error), privacy: .public)")
    }
  }

  /// The same rule the draw applies, over the visits last read. A tap on a craving only
  /// recomputes in memory (NFR2.7).
  private var assessment: CandidateAssessment? {
    guard let history else { return nil }
    return VisitAssessment.assess(
      places: allPlaces, history: history, settings: settings.current, filters: filters,
      position: location.lastKnownPosition)
  }

  /// In board order.
  var candidates: [SavedPlace] { assessment?.eligible ?? [] }

  var count: Int { candidates.count }

  var countLabel: String {
    let assessment = assessment
    let count = assessment?.eligible.count ?? 0
    let places = CountText.places(count)
    return assessment?.recentsReleased == true
      ? "\(places), incluindo visitados há pouco" : "\(places) na disputa"
  }

  var emptyState: EmptyState? {
    guard load == .ready, source == .myList, let assessment, let history,
      assessment.eligible.isEmpty
    else {
      return nil
    }
    guard allPlaces.contains(where: { !$0.archived }) else { return EmptyState(kind: .emptyList) }
    if assessment.onlyWouldNotReturn { return EmptyState(kind: .onlyWouldNotReturn) }
    let loosen = DrawRules.loosen(
      places: allPlaces, filters: filters, position: location.lastKnownPosition,
      eligible: { history.latestByPlace[$0.id]?.wouldReturn != .no })
    return EmptyState(kind: .zeroResults, loosen: loosen)
  }

  var emptyReason: String? { emptyState?.message }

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
    guard load == .ready, round == nil, duo == nil, !isDrawing else { return false }
    return source == .nearby ? true : !candidates.isEmpty
  }

  // MARK: - Two people (BR23.1)

  /// The two-person mode in progress; its marks live only inside it.
  private(set) var duo: DuoModel?

  var isDuo: Bool { company == .duo }

  /// "Começar a dois" takes the place of "Sortear" while "A dois" is chosen.
  var drawTitle: String { isDuo ? "Começar a dois" : "Sortear" }

  /// Opens the first turn, neutral; of this screen only the source and the distance go
  /// (BR23.2, BR23.4). Under the same conditions as the normal draw.
  func startDuo() {
    guard isDuo, canDraw else { return }
    error = nil
    searchState = nil
    duo = DuoModel(
      base: DrawFilters(source: source, distance: distance), draw: drawing,
      onExit: { [weak self] in self?.duo = nil })
  }

  /// Why the last "Perto de mim" draw gave nothing; the filters stay as they were
  /// (BR12.6).
  private(set) var searchState: EmptyState?
  private(set) var isSearching = false

  func draw() async {
    guard canDraw else { return }
    #if DEBUG
      TimeSignpost.begin("sortear")
      TimeMarks.drawStarted()
    #endif
    isDrawing = true
    isSearching = source == .nearby
    defer {
      isDrawing = false
      isSearching = false
    }
    error = nil
    searchState = nil
    do throws(DrawError) {
      round = try await drawing.startRound(filters)
    } catch {
      switch error {
      case .superseded: break
      case .noLocation: searchState = EmptyState(kind: .noLocation)
      case .offline: searchState = EmptyState(kind: .offline)
      case .searchFailed: searchState = EmptyState(kind: .searchFailed)
      case .noMatch: searchState = EmptyState(kind: .zeroResults)
      case .emptyList: searchState = EmptyState(kind: .emptyList)
      case .onlyWouldNotReturn: searchState = EmptyState(kind: .onlyWouldNotReturn)
      case .data:
        AppLog.draw.error("draw failed: \(String(describing: error), privacy: .public)")
        self.error = "Não deu para sortear. Tente de novo."
      }
    }
  }

  /// "Tentar de novo" after a failed search.
  func retry() async {
    await draw()
  }

  func finishRound() {
    round = nil
    duo = nil
  }
}
