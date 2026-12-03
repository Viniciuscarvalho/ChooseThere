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
  /// The number and the first names of the places in the running (BR23.2).
  func preview(_ filters: DrawFilters) async throws(DrawError) -> DrawPreview
  func startRound(_ filters: DrawFilters) async throws(DrawError) -> DrawRound
  /// Re-draw, "Não hoje" and "Os que saíram" work on the round already in memory.
  func redraw(_ round: DrawRound) throws(DrawError) -> DrawRound
  func skip(_ place: DrawCandidate, in round: DrawRound) throws(DrawError) -> DrawRound
  func leftOut(_ round: DrawRound) -> [DrawCandidate]
  func select(_ place: DrawCandidate, in round: DrawRound) -> DrawRound
  /// The only entry of "Bora"; call it only after Maps opened.
  func confirmBora(_ place: PlaceSnapshot) throws(DataStoreError)
}

extension DrawServing {
  /// A service with no names to show gives the number alone.
  func preview(_ filters: DrawFilters) async throws(DrawError) -> DrawPreview {
    DrawPreview(count: try await count(filters), names: [])
  }
}

@MainActor
final class DrawService: DrawServing {
  private let places: any PlacesProviding
  private let visits: any VisitRecording
  private let location: any LocationProviding
  private let settings: (any SettingsStoring)?
  private let nearby: (any V2NearbySearching)?
  private let calendar: Calendar
  private var random: AnyGenerator
  /// Each round takes the next number; an answer for an older number is dropped (NFR9.20).
  private var generation = 0

  /// Without `settings` the defaults apply; without `nearby` "Perto de mim" fails.
  init(
    places: any PlacesProviding,
    visits: any VisitRecording,
    location: any LocationProviding,
    settings: (any SettingsStoring)? = nil,
    nearby: (any V2NearbySearching)? = nil,
    random: any RandomNumberGenerator = SystemRandomNumberGenerator(),
    calendar: Calendar = .current
  ) {
    self.places = places
    self.visits = visits
    self.location = location
    self.settings = settings
    self.nearby = nearby
    self.calendar = calendar
    self.random = AnyGenerator(base: random)
  }

  func count(_ filters: DrawFilters) async throws(DrawError) -> DrawCount {
    let all = try allPlaces()
    return assess(all, history: try history(for: all), filters: filters).count
  }

  func preview(_ filters: DrawFilters) async throws(DrawError) -> DrawPreview {
    let all = try allPlaces()
    let assessment = assess(all, history: try history(for: all), filters: filters)
    return DrawPreview(
      count: assessment.count,
      names: assessment.eligible.prefix(BoardLayout.maximumNames).map(\.name))
  }

  /// Uses the position already known: a draw never waits for the system (NFR2.5).
  func startRound(_ filters: DrawFilters) async throws(DrawError) -> DrawRound {
    generation += 1
    if filters.source == .nearby { return try await startNearbyRound(filters, number: generation) }
    let all = try allPlaces()
    guard all.contains(where: { !$0.archived }) else { throw .emptyList }
    let history = try history(for: all)
    let assessment = assess(all, history: history, filters: filters)
    let candidates = assessment.eligible.map {
      DrawCandidate(place: $0, weight: assessment.assessments[$0.id]?.weight ?? 1)
    }
    return try makeRound(
      filters: filters, candidates: candidates, history: history,
      recentsReleased: assessment.recentsReleased,
      onlyWouldNotReturn: assessment.onlyWouldNotReturn)
  }

  /// A new round: the limit of re-draws and the lists of the last one start over (BR14.4).
  private func makeRound(
    filters: DrawFilters, candidates: [DrawCandidate], history: VisitDigest,
    recentsReleased: Bool, onlyWouldNotReturn: Bool, offline: Bool = false
  ) throws(DrawError) -> DrawRound {
    guard let winner = DrawRules.pick(from: candidates, weight: \.weight, using: &random) else {
      throw onlyWouldNotReturn ? .onlyWouldNotReturn : .noMatch
    }
    return DrawRound(
      filters: filters, candidates: candidates, current: winner,
      reason: DrawRules.reason(latest: history.latestByPlace[winner.id], travel: nil),
      redrawsLeft: candidates.count > 1 ? DrawRound.redrawLimit : 0,
      shownIds: [winner.id], recentsReleased: recentsReleased,
      usedOwnListBecauseOffline: offline)
  }

  /// Another place of the same round; reads nothing again (BR14.1).
  func redraw(_ round: DrawRound) throws(DrawError) -> DrawRound {
    guard let next = DrawRules.redraw(round, using: &random) else { throw .noMatch }
    return next
  }

  func skip(_ place: DrawCandidate, in round: DrawRound) throws(DrawError) -> DrawRound {
    if place.id == round.current.id {
      return DrawRules.skip(round, using: &random)
    }
    var marked = round
    if !marked.skippedIds.contains(place.id) { marked.skippedIds.append(place.id) }
    marked.lastShown.removeAll { $0.id == place.id }
    return marked
  }

  func leftOut(_ round: DrawRound) -> [DrawCandidate] {
    DrawRules.leftOut(round)
  }

  func select(_ place: DrawCandidate, in round: DrawRound) -> DrawRound {
    DrawRules.select(place, in: round)
  }

  func confirmBora(_ place: PlaceSnapshot) throws(DataStoreError) {
    try visits.setPendingBora(place)
  }

  // MARK: - Perto de mim

  /// Searches Apple Maps, then applies the same rules as the list to what it found
  /// (BR12.1 to BR12.6).
  private func startNearbyRound(_ filters: DrawFilters, number: Int) async throws(DrawError)
    -> DrawRound
  {
    guard location.authorization == .authorized else { throw .noLocation }
    var known = location.lastKnownPosition
    if known == nil { known = await location.position() }
    guard let position = known else { throw .noLocation }
    guard number == generation else { throw .superseded }

    let query = NearbyRules.query(for: filters)
    let batches: [NearbyBatch]
    do throws(DrawError) {
      batches = try await search(query, around: position)
    } catch {
      guard number == generation else { throw .superseded }
      guard error == .offline else { throw error }
      return try ownListRound(filters)
    }
    guard number == generation else { throw .superseded }

    let all = try allPlaces()
    let history = try history(for: all)
    let found = NearbyRules.within(
      NearbyRules.merge(batches), of: position, meters: query.radiusMeters)
    var assessed: [SavedPlace] = []
    var byId: [String: DrawCandidate] = [:]
    for result in found {
      let candidate = identify(result, among: all, history: history)
      guard byId[candidate.id] == nil else { continue }
      byId[candidate.id] = candidate
      assessed.append(Self.assessable(candidate, all: all))
    }
    let assessment = VisitAssessment.assess(
      places: assessed, history: history, settings: settings?.current ?? AppSettings(),
      filters: filters, position: position)
    let candidates = assessment.eligible.compactMap { place -> DrawCandidate? in
      guard var candidate = byId[place.id] else { return nil }
      candidate.weight = assessment.assessments[place.id]?.weight ?? 1
      return candidate
    }
    return try makeRound(
      filters: filters, candidates: candidates, history: history,
      recentsReleased: assessment.recentsReleased,
      onlyWouldNotReturn: assessment.onlyWouldNotReturn)
  }

  /// All the searches at once; one failure fails the whole search, so a partial answer
  /// never biases the draw.
  private func search(_ query: NearbyQuery, around position: Coordinate) async throws(DrawError)
    -> [NearbyBatch]
  {
    guard let searcher = nearby else { throw .searchFailed }
    let terms: [Cuisine?] = query.terms.isEmpty ? [nil] : query.terms
    let radius = query.radiusMeters
    let limit = query.limitPerTerm
    let outcomes = await withTaskGroup(of: (Int, Result<[PlaceSnapshot], DrawError>).self) {
      group in
      for (index, term) in terms.enumerated() {
        group.addTask {
          (index, await Self.run(searcher, term, position, radius, limit))
        }
      }
      var collected: [(Int, Result<[PlaceSnapshot], DrawError>)] = []
      for await outcome in group { collected.append(outcome) }
      return collected.sorted { $0.0 < $1.0 }
    }
    var batches: [NearbyBatch] = []
    var failure: DrawError?
    for (index, outcome) in outcomes {
      switch outcome {
      case .success(let results):
        batches.append(NearbyBatch(term: terms[index], results: results))
      case .failure(let error):
        failure = failure == .offline ? .offline : error
      }
    }
    if let failure { throw failure }
    return batches
  }

  nonisolated private static func run(
    _ searcher: any V2NearbySearching, _ term: Cuisine?, _ position: Coordinate,
    _ radius: Int, _ limit: Int
  ) async -> Result<[PlaceSnapshot], DrawError> {
    do throws(DrawError) {
      return .success(
        try await searcher.search(term: term, around: position, radiusMeters: radius, limit: limit))
    } catch {
      return .failure(error)
    }
  }

  /// Without internet the person's own list is drawn, with the notice (BR12.4).
  private func ownListRound(_ filters: DrawFilters) throws(DrawError) -> DrawRound {
    let all = try allPlaces()
    guard all.contains(where: { !$0.archived }) else { throw .offline }
    let history = try history(for: all)
    let assessment = assess(all, history: history, filters: filters)
    let candidates = assessment.eligible.map {
      DrawCandidate(place: $0, weight: assessment.assessments[$0.id]?.weight ?? 1)
    }
    return try makeRound(
      filters: filters, candidates: candidates, history: history,
      recentsReleased: assessment.recentsReleased,
      onlyWouldNotReturn: assessment.onlyWouldNotReturn, offline: true)
  }

  /// A result that is the same place as a saved or visited one is that place (BR12.5).
  private func identify(
    _ result: PlaceSnapshot, among all: [SavedPlace], history: VisitDigest
  ) -> DrawCandidate {
    if let saved = all.first(where: { !$0.archived && PlaceMatching.isSamePlace($0.snapshot, result) }) {
      return DrawCandidate(place: saved)
    }
    if let visit = history.latestByPlace.values.first(where: {
      PlaceMatching.isSamePlace(Self.snapshot(of: $0), result)
    }) {
      var snapshot = result
      snapshot.restaurantId = visit.restaurantId
      return DrawCandidate(
        id: visit.restaurantId, result: snapshot, source: .myList, saved: false)
    }
    return DrawCandidate(id: Self.key(of: result), result: result, source: .nearby, saved: false)
  }

  /// What the visit rules need to judge a candidate.
  nonisolated private static func assessable(_ candidate: DrawCandidate, all: [SavedPlace])
    -> SavedPlace
  {
    if candidate.saved, let saved = all.first(where: { $0.id == candidate.id }) { return saved }
    return SavedPlace(
      id: candidate.id, name: candidate.name, cuisine: candidate.cuisine,
      latitude: candidate.snapshot.latitude, longitude: candidate.snapshot.longitude,
      origin: .nearby)
  }

  nonisolated private static func snapshot(of visit: PlaceVisit) -> PlaceSnapshot {
    PlaceSnapshot(
      restaurantId: visit.restaurantId, name: visit.restaurantName, latitude: visit.latitude,
      longitude: visit.longitude, cuisine: visit.cuisine)
  }

  /// Stable for the same result within a round.
  nonisolated private static func key(of result: PlaceSnapshot) -> String {
    let latitude = (result.latitude ?? 0).formatted(.number.precision(.fractionLength(5)))
    let longitude = (result.longitude ?? 0).formatted(.number.precision(.fractionLength(5)))
    return "maps:\(result.name)|\(latitude)|\(longitude)"
  }

  private func assess(
    _ all: [SavedPlace], history: VisitDigest, filters: DrawFilters
  ) -> CandidateAssessment {
    VisitAssessment.assess(
      places: all, history: history, settings: settings?.current ?? AppSettings(),
      filters: filters, position: location.lastKnownPosition)
  }

  /// One read of the visits, whatever the number of places (NFR2.8).
  private func history(for places: [SavedPlace]) throws(DrawError) -> VisitDigest {
    do throws(DataStoreError) {
      return VisitDigest(
        try visits.visits(), calendar: calendar, existingPlaceIds: Set(places.map(\.id)))
    } catch {
      throw .data(error)
    }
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
