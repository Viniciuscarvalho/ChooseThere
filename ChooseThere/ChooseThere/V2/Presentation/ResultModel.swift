//
//  ResultModel.swift
//  ChooseThere V2
//
//  State of the result screen: travel time, the reason and "Bora" (BR3.3, BR3.4, BR4.1).
//

import Observation

@MainActor
@Observable
final class ResultModel {
  let round: DrawRound
  private(set) var travel: TravelTime?
  /// Fixed the first time the result is shown.
  private(set) var reason: String?
  private(set) var boraDone = false
  var alert: String?
  @ObservationIgnored private(set) var travelTask: Task<Void, Never>?

  @ObservationIgnored private var isOpening = false
  @ObservationIgnored private let visits: any VisitRecording
  @ObservationIgnored private let location: any LocationProviding
  @ObservationIgnored private let draw: any DrawServing
  @ObservationIgnored private let maps: any MapsOpening

  private static let mapsFailure =
    "O Mapas não abriu. Confira se o app Mapas está instalado e tente de novo."

  init(
    round: DrawRound,
    visits: any VisitRecording,
    location: any LocationProviding,
    draw: any DrawServing,
    maps: any MapsOpening
  ) {
    self.round = round
    self.visits = visits
    self.location = location
    self.draw = draw
    self.maps = maps
  }

  var details: ResultDetails {
    ResultDetails(place: round.current, position: location.lastKnownPosition, travel: travel)
  }

  /// Asked when the draw happens, before the animation; nothing waits for it.
  func requestTravel() {
    guard travelTask == nil, let coordinate = round.current.coordinate else { return }
    travelTask = Task { [location] in
      let time = await location.travelTime(to: coordinate)
      guard !Task.isCancelled else { return }
      travel = time
    }
  }

  /// Chooses the reason with what is known now.
  func show() {
    guard reason == nil else { return }
    do throws(DataStoreError) {
      let latest = try visits.latest(for: round.current.snapshot)
      reason = DrawRules.reason(latest: latest, travel: travel)
    } catch {
      reason = round.reason
    }
  }

  func bora() async {
    guard !isOpening else { return }
    isOpening = true
    defer { isOpening = false }
    switch await BoraFlow.run(round.current.snapshot, maps: maps, draw: draw) {
    case .registered:
      boraDone = true
    case .mapsFailed:
      alert = Self.mapsFailure
    case .saveFailed:
      alert = "O Mapas abriu, mas o Bora não foi guardado. Toque em Bora para tentar de novo."
    }
  }

  /// Only opens the route again; records nothing.
  func openAgain() async {
    if await !maps.open(round.current.snapshot) {
      alert = Self.mapsFailure
    }
  }

  func leave() {
    travelTask?.cancel()
  }
}
