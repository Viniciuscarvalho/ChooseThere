//
//  DrawService.swift
//  ChooseThere V2
//
//  Counts candidates, starts a round and takes the "Bora" (contract C2).
//

import Foundation

@MainActor
protocol DrawServing {
  func count(_ filters: DrawFilters) async throws(DrawError) -> DrawCount
  func startRound(_ filters: DrawFilters) async throws(DrawError) -> DrawRound
  /// The only entry of "Bora"; call it only after Maps opened.
  func confirmBora(_ place: PlaceSnapshot) throws(DataStoreError)
}

@MainActor
final class DrawService: DrawServing {
  private let places: any PlacesProviding
  private let visits: any VisitRecording
  private let location: any LocationProviding
  private var random: AnyGenerator

  init(
    places: any PlacesProviding,
    visits: any VisitRecording,
    location: any LocationProviding,
    random: any RandomNumberGenerator = SystemRandomNumberGenerator()
  ) {
    self.places = places
    self.visits = visits
    self.location = location
    self.random = AnyGenerator(base: random)
  }

  func count(_ filters: DrawFilters) async throws(DrawError) -> DrawCount {
    let all = try allPlaces()
    let candidates = DrawRules.candidates(
      from: all, filters: filters, position: location.lastKnownPosition)
    return DrawCount(value: candidates.count, includesRecents: false)
  }

  /// Uses the position already known: a draw never waits for the system (NFR2.5).
  func startRound(_ filters: DrawFilters) async throws(DrawError) -> DrawRound {
    let all = try allPlaces()
    guard all.contains(where: { !$0.archived }) else { throw .emptyList }
    let candidates = DrawRules.candidates(
      from: all, filters: filters, position: location.lastKnownPosition)
    guard let winner = DrawRules.pick(from: candidates, using: &random) else { throw .noMatch }
    let latest: PlaceVisit?
    do throws(DataStoreError) {
      latest = try visits.latest(for: winner.snapshot)
    } catch {
      throw .data(error)
    }
    return DrawRound(
      filters: filters, candidates: candidates, current: winner,
      reason: DrawRules.reason(latest: latest, travel: nil), shownIds: [winner.id])
  }

  func confirmBora(_ place: PlaceSnapshot) throws(DataStoreError) {
    try visits.setPendingBora(place)
  }

  private func allPlaces() throws(DrawError) -> [SavedPlace] {
    do throws(DataStoreError) {
      return try places.all()
    } catch {
      throw .data(error)
    }
  }
}

/// Lets the injected generator be passed `inout` to the standard library.
nonisolated private struct AnyGenerator: RandomNumberGenerator {
  var base: any RandomNumberGenerator

  mutating func next() -> UInt64 {
    base.next()
  }
}
