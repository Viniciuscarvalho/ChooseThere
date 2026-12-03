//
//  ResultModel.swift
//  ChooseThere V2
//
//  State of the result screen: travel time, the reason and "Bora" (BR3.3, BR3.4, BR4.1).
//

import Observation
import OSLog

@MainActor
@Observable
final class ResultModel {
  private(set) var round: DrawRound
  private(set) var travel: TravelTime?
  /// Apple Maps results saved during this round, by candidate id.
  private(set) var savedIds: Set<String> = []
  /// Fixed the first time the result is shown.
  private(set) var reason: String?
  /// "demorou" or "decepcionante" on the last visit (BR8.7).
  private(set) var warning: String?
  private(set) var boraDone = false
  /// The picture of the place, if there is one (BR21.1).
  private(set) var imageData: Data?
  var alert: String?
  @ObservationIgnored private(set) var travelTask: Task<Void, Never>?

  @ObservationIgnored private var isOpening = false
  @ObservationIgnored private var imageAttempts: Set<String> = []
  @ObservationIgnored private var left = false
  @ObservationIgnored private let images: (any ImageProviding)?
  @ObservationIgnored private let visits: any VisitRecording
  @ObservationIgnored private let location: any LocationProviding
  @ObservationIgnored private let draw: any DrawServing
  @ObservationIgnored private let maps: any MapsOpening
  @ObservationIgnored private let reminder: (any ReminderScheduling)?
  @ObservationIgnored private let places: (any PlacesProviding)?
  @ObservationIgnored private let editing: (any PlacesEditing)?
  /// "Quero ir" of the places seen in this round, by candidate id.
  private var wantToGoState: [String: Bool] = [:]

  private static let mapsFailure =
    "O Mapas não abriu. Confira se o app Mapas está instalado e tente de novo."

  init(
    round: DrawRound,
    visits: any VisitRecording,
    location: any LocationProviding,
    draw: any DrawServing,
    maps: any MapsOpening,
    reminder: (any ReminderScheduling)? = nil,
    places: (any PlacesProviding)? = nil,
    editing: (any PlacesEditing)? = nil,
    images: (any ImageProviding)? = nil
  ) {
    self.images = images
    self.round = round
    self.places = places
    self.editing = editing
    self.visits = visits
    self.location = location
    self.draw = draw
    self.maps = maps
    self.reminder = reminder
  }

  var details: ResultDetails {
    ResultDetails(candidate: round.current, position: location.lastKnownPosition, travel: travel)
  }

  /// Asked when the draw happens, before the animation; nothing waits for it.
  func requestTravel() {
    guard travelTask == nil, let coordinate = round.current.snapshot.coordinate else { return }
    travelTask = Task { [location] in
      let time = await location.travelTime(to: coordinate)
      guard !Task.isCancelled else { return }
      travel = time
    }
  }

  /// Chooses the reason with what is known now.
  func show() {
    loadWantToGo()
    guard reason == nil else { return }
    do throws(DataStoreError) {
      let latest = try visits.latest(for: round.current.snapshot)
      reason = DrawRules.reason(latest: latest, travel: travel)
      warning = VisitAssessment.warningLine(latest?.tags ?? [])
    } catch {
      reason = round.reason
    }
  }

  func bora() async {
    guard !isOpening else { return }
    isOpening = true
    defer { isOpening = false }
    switch await BoraFlow.run(
      round.current.snapshot, maps: maps, draw: draw, reminder: reminder)
    {
    case .registered:
      boraDone = true
    case .mapsFailed:
      AppLog.draw.error("maps did not open")  // no name, address or position
      alert = Self.mapsFailure
    case .saveFailed:
      alert = "O Mapas abriu, mas o Bora não foi guardado. Toque em Bora para tentar de novo."
    }
  }

  // MARK: - Picture (BR21.1)

  /// The stored picture of the place on screen, or one attempt per place to make it. An
  /// Apple Maps result that was not saved has none. No picture means only the name; nothing
  /// here is an error to show, and an answer for a place that left is dropped.
  func loadImage() async {
    guard !left, let images else { return }
    let current = round.current
    guard let id = current.snapshot.restaurantId ?? (current.saved ? current.id : nil) else {
      return
    }
    if let stored = await images.image(for: id) {
      if !left, round.current.id == current.id { imageData = stored }
      return
    }
    guard !imageAttempts.contains(current.id), current.snapshot.coordinate != nil else { return }
    imageAttempts.insert(current.id)
    let generated = await images.generate(for: current.snapshot)
    guard !left, !Task.isCancelled, round.current.id == current.id else { return }
    imageData = generated
  }

  /// Only opens the route again; records nothing.
  func openAgain() async {
    if await !maps.open(round.current.snapshot) {
      AppLog.draw.error("maps did not open")
      alert = Self.mapsFailure
    }
  }

  // MARK: - Round (BR14)

  var redrawsLeft: Int { round.canRedraw ? round.redrawsLeft : 0 }
  var canRedraw: Bool { round.canRedraw }
  /// Up to the last three that came out (BR14.3).
  var leftOut: [DrawCandidate] { draw.leftOut(round) }

  /// Another place of the same round.
  func redraw() async {
    guard let next = try? draw.redraw(round) else { return }
    change(to: next)
  }

  /// "Não hoje": the place leaves the round and does not come back.
  func skipCurrent() async {
    guard let next = try? draw.skip(round.current, in: round) else { return }
    change(to: next)
  }

  func chooseLeftOut(_ candidate: DrawCandidate) async {
    change(to: draw.select(candidate, in: round))
  }

  /// What belonged to the old place is cleared; nothing is pending in Maps (BR13.3).
  private func change(to next: DrawRound) {
    guard next.current.id != round.current.id else {
      round = next
      return
    }
    travelTask?.cancel()
    travelTask = nil
    travel = nil
    reason = nil
    warning = nil
    imageData = nil
    boraDone = false
    alert = nil
    round = next
    requestTravel()
    show()
  }

  // MARK: - Save (BR15.1)

  var isSaved: Bool { round.current.saved || savedIds.contains(round.current.id) }

  /// "Salvar" is offered only for a result of Apple Maps.
  var showsSave: Bool { places != nil && round.current.source == .nearby }

  /// Adds the Apple Maps result to the list; the visits then link to the listed place.
  func save() {
    guard !isSaved, let places else { return }
    do throws(DataStoreError) {
      let saved = try places.saveResult(round.current.snapshot)
      savedIds.insert(round.current.id)
      round.current.snapshot.restaurantId = saved.id
      if let index = round.candidates.firstIndex(where: { $0.id == round.current.id }) {
        round.candidates[index].snapshot.restaurantId = saved.id
      }
    } catch {
      AppLog.failure(AppLog.nearby, "save result", error, error)  // kind only, no data
      alert = "Não deu para salvar. Tente de novo."
    }
  }

  // MARK: - Quero ir (BR19.1, BR19.2)

  /// "Quero ir" is offered where there is a list to write to.
  var showsWantToGo: Bool { editing != nil }

  var isWantToGo: Bool { wantToGoState[round.current.id] ?? false }

  /// Reads the mark of a place of the list once; an Apple Maps result starts unmarked.
  private func loadWantToGo() {
    let id = round.current.id
    guard wantToGoState[id] == nil else { return }
    guard round.current.saved, let places, let all = try? places.all() else { return }
    wantToGoState[id] = all.first { $0.id == id }?.wantToGo ?? false
  }

  /// Marks or unmarks. A result of Apple Maps is saved with the mark in one write;
  /// a failure leaves everything as it was.
  func toggleWantToGo() {
    guard let editing else { return }
    let current = round.current
    let next = !isWantToGo
    do throws(DataStoreError) {
      if current.saved || savedIds.contains(current.id) {
        try editing.setWantToGo(id: round.current.snapshot.restaurantId ?? current.id, next)
      } else {
        let saved = try editing.markWantToGo(current.snapshot)
        savedIds.insert(current.id)
        round.current.snapshot.restaurantId = saved.id
        if let index = round.candidates.firstIndex(where: { $0.id == current.id }) {
          round.candidates[index].snapshot.restaurantId = saved.id
        }
      }
      wantToGoState[current.id] = next
    } catch {
      AppLog.places.error("result mark \(String(describing: error), privacy: .public)")
      alert = "Não deu para marcar. Tente de novo."
    }
  }

  func leave() {
    left = true
    travelTask?.cancel()
  }
}
