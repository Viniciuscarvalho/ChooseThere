//
//  V2RoundTests.swift
//  ChooseThereTests
//
//  The round: what to loosen, re-draws, "Não hoje" and "Os que saíram" (BR11.1, BR11.2,
//  BR14.1 to BR14.4).
//

import XCTest

@testable import ChooseThere

@MainActor
final class V2RoundTests: XCTestCase {
  /// Praça da Sé.
  private let here = Coordinate(latitude: -23.5503, longitude: -46.6339)
  private let far = Coordinate(latitude: -23.6200, longitude: -46.7000)

  // MARK: - What to loosen (BR11.1)

  func testLoosenSuggestsTheFilterThatFreesMostWithTheNumber() {
    // Two italians hidden by distance only; one bar hidden by the avoided cuisine only.
    let places = [
      place("i1", .italiana, at: far), place("i2", .italiana, at: far), place("b", .bar, at: here),
    ]
    let filters = DrawFilters(distance: .km3, excludedCuisines: [.bar])

    XCTAssertEqual(
      DrawRules.loosen(places: places, filters: filters, position: here),
      LoosenSuggestion(filter: .distance, freed: 2))

    let bars = [place("b1", .bar, at: here), place("b2", .bar, at: here), place("i", .italiana)]
    XCTAssertEqual(
      DrawRules.loosen(
        places: bars, filters: DrawFilters(distance: .any, excludedCuisines: [.bar]),
        position: here),
      LoosenSuggestion(filter: .excludedCuisine, freed: 2))
  }

  func testLoosenTieFollowsDistanceThenAvoidedThenIncluded() {
    // Distance and the avoided cuisine each free one place.
    let byDistance = place("d", .italiana, at: far)
    let byAvoided = place("a", .bar, at: here)
    XCTAssertEqual(
      DrawRules.loosen(
        places: [byDistance, byAvoided],
        filters: DrawFilters(distance: .km1, excludedCuisines: [.bar]), position: here)?.filter,
      .distance)

    // The avoided cuisine and the included one each free one place.
    let avoidedOnly = place("x", .italiana)  // included, but avoided
    let includedOnly = place("y", .japonesa)  // not included
    let tie = DrawFilters(
      distance: .any, includedCuisines: [.bar, .italiana], excludedCuisines: [.italiana])
    XCTAssertEqual(
      DrawRules.loosen(places: [avoidedOnly, includedOnly], filters: tie, position: here)?.filter,
      .excludedCuisine)

    let onlyIncluded = DrawFilters(distance: .any, includedCuisines: [.italiana])
    XCTAssertEqual(
      DrawRules.loosen(places: [place("n", .bar)], filters: onlyIncluded, position: here),
      LoosenSuggestion(filter: .includedCuisine, freed: 1))
  }

  func testLoosenHasNothingToSuggestWhenNoFilterFreesAPlace() {
    XCTAssertNil(DrawRules.loosen(places: [], filters: DrawFilters(), position: here))
    XCTAssertNil(
      DrawRules.loosen(
        places: [place("a", .bar, archived: true)], filters: DrawFilters(excludedCuisines: [.bar]),
        position: here))
  }

  func testLoosenCountsOnlyPlacesThatWouldReallyComeOut() {
    let places = [place("no", .bar), place("ok", .bar)]
    let filters = DrawFilters(distance: .any, excludedCuisines: [.bar])

    let suggestion = DrawRules.loosen(
      places: places, filters: filters, position: nil, eligible: { $0.id != "no" })

    XCTAssertEqual(suggestion, LoosenSuggestion(filter: .excludedCuisine, freed: 1))
  }

  func testEmptyStatesSayWhatHappened() {
    let loosen = LoosenSuggestion(filter: .distance, freed: 1)

    XCTAssertTrue(EmptyState(kind: .zeroResults, loosen: loosen).message.contains("1 lugar"))
    XCTAssertTrue(
      EmptyState(kind: .onlyWouldNotReturn).message.contains("não voltaria"))
    XCTAssertTrue(EmptyState(kind: .emptyList).message.contains("vazia"))
    XCTAssertTrue(EmptyState(kind: .noLocation).message.contains("localização"))
    XCTAssertTrue(EmptyState(kind: .offline).message.contains("internet"))
    XCTAssertTrue(EmptyState(kind: .searchFailed).message.contains("filtros"))
  }

  // MARK: - Re-draw (BR14.1)

  func testRedrawGivesAnotherPlaceSpendsOneAndNeverRepeats() throws {
    var generator = SeededRandomNumberGenerator(seed: 3)
    var round = makeRound(ids: ["a", "b", "c", "d"], current: "a")
    var seen = ["a"]

    for left in [2, 1, 0] {
      round = try XCTUnwrap(DrawRules.redraw(round, using: &generator))
      seen.append(round.current.id)
      XCTAssertEqual(round.redrawsLeft, left)
    }

    XCTAssertEqual(Set(seen).count, 4, "no place twice in a round")
    XCTAssertEqual(round.shownIds, seen)
    XCTAssertNil(DrawRules.redraw(round, using: &generator), "no re-draws left")
  }

  func testRedrawSkipsMarkedPlacesAndStopsWhenNothingIsLeft() {
    var generator = SeededRandomNumberGenerator(seed: 1)
    var round = makeRound(ids: ["a", "b", "c"], current: "a")
    round.skippedIds = ["b"]

    let next = DrawRules.redraw(round, using: &generator)

    XCTAssertEqual(next?.current.id, "c")
    XCTAssertNil(next.flatMap { DrawRules.redraw($0, using: &generator) }, "none left to show")
  }

  func testRedrawFavorsTheHeavierCandidate() throws {
    var generator = SeededRandomNumberGenerator(seed: 9)
    var heavy = 0
    for _ in 0..<1_000 {
      var round = makeRound(ids: ["a", "light", "heavy"], current: "a")
      round.candidates[2].weight = 3
      if try XCTUnwrap(DrawRules.redraw(round, using: &generator)).current.id == "heavy" {
        heavy += 1
      }
    }
    // Three out of four, with room for the generator.
    XCTAssertEqual(Double(heavy), 750, accuracy: 60)
  }

  func testEqualChanceWhenAllWeightsAreEqual() throws {
    var generator = SeededRandomNumberGenerator(seed: 5)
    var first = 0
    for _ in 0..<1_000 {
      let round = makeRound(ids: ["a", "b", "c"], current: "a")
      if try XCTUnwrap(DrawRules.redraw(round, using: &generator)).current.id == "b" { first += 1 }
    }
    XCTAssertEqual(Double(first), 500, accuracy: 70)
  }

  // MARK: - "Não hoje" (BR14.2)

  func testNotTodayMarksThePlaceAndDrawsAnotherSpendingOne() throws {
    var generator = SeededRandomNumberGenerator(seed: 4)
    let round = makeRound(ids: ["a", "b", "c"], current: "a")

    let next = DrawRules.skip(round, using: &generator)

    XCTAssertEqual(next.skippedIds, ["a"])
    XCTAssertNotEqual(next.current.id, "a")
    XCTAssertEqual(next.redrawsLeft, 2)
    XCTAssertFalse(next.lastShown.contains { $0.id == "a" }, "marked places are not left out")
  }

  func testNotTodayWithoutRedrawsOnlyTakesThePlaceOutOfTheOptions() {
    var generator = SeededRandomNumberGenerator(seed: 4)
    var round = makeRound(ids: ["a", "b"], current: "a")
    round.redrawsLeft = 0

    let next = DrawRules.skip(round, using: &generator)

    XCTAssertEqual(next.skippedIds, ["a"])
    XCTAssertEqual(next.current.id, "a")
    XCTAssertEqual(next.redrawsLeft, 0)
    XCTAssertTrue(next.isCurrentSkipped)
  }

  // MARK: - "Os que saíram" (BR14.3)

  func testLeftOutHasUpToThreeFromTheMostRecentWithoutMarkedOnes() {
    var generator = SeededRandomNumberGenerator(seed: 2)
    var round = makeRound(ids: ["a", "b", "c", "d", "e"], current: "a")
    var order = ["a"]
    for _ in 0..<3 {
      round = DrawRules.redraw(round, using: &generator) ?? round
      order.append(round.current.id)
    }

    // The current one is on screen; the three before it come out, newest first.
    XCTAssertEqual(DrawRules.leftOut(round).map(\.id), Array(order.dropLast().reversed()))

    round.skippedIds = [order[2]]
    XCTAssertEqual(DrawRules.leftOut(round).map(\.id), [order[1], order[0]])
  }

  func testChoosingOneOfThemOpensItsResult() throws {
    var generator = SeededRandomNumberGenerator(seed: 2)
    var round = makeRound(ids: ["a", "b", "c"], current: "a")
    round = try XCTUnwrap(DrawRules.redraw(round, using: &generator))
    let before = round.current
    let first = try XCTUnwrap(DrawRules.leftOut(round).first)

    let chosen = DrawRules.select(first, in: round)

    XCTAssertEqual(chosen.current, first)
    XCTAssertEqual(DrawRules.leftOut(chosen).map(\.id), [before.id])
    XCTAssertEqual(chosen.redrawsLeft, round.redrawsLeft, "choosing one spends nothing")
  }

  func testWithNobodyLeftOutThereIsNothingToShow() {
    XCTAssertEqual(DrawRules.leftOut(makeRound(ids: ["a"], current: "a")), [])
  }

  // MARK: - Round start (BR14.4)

  func testOneCandidateHasNoRedrawAndANewRoundResetsEverything() async throws {
    let service = DrawService(
      places: FakePlaces([place("a", .bar), place("b", .bar), place("c", .bar)]),
      visits: FakeVisits(), location: FakeLocation(),
      random: SeededRandomNumberGenerator(seed: 8))

    var first = try await service.startRound(DrawFilters())
    first = try service.redraw(first)
    first = try service.skip(first.current, in: first)
    XCTAssertEqual(first.redrawsLeft, 1)
    XCTAssertFalse(first.skippedIds.isEmpty)

    let second = try await service.startRound(DrawFilters())
    XCTAssertEqual(second.redrawsLeft, 3)
    XCTAssertEqual(second.skippedIds, [])
    XCTAssertEqual(second.shownIds, [second.current.id])
    XCTAssertEqual(second.lastShown, [])

    let single = DrawService(
      places: FakePlaces([place("a", .bar)]), visits: FakeVisits(), location: FakeLocation())
    let alone = try await single.startRound(DrawFilters())
    XCTAssertEqual(alone.redrawsLeft, 0)
    XCTAssertFalse(alone.canRedraw)
    XCTAssertThrowsError(try single.redraw(alone))
  }

  func testTheServiceDoesNotReadPlacesOrVisitsAgainOnRedraw() async throws {
    let visits = FakeVisits()
    let service = DrawService(
      places: FakePlaces((0..<6).map { place("\($0)", .bar) }), visits: visits,
      location: FakeLocation(), random: SeededRandomNumberGenerator(seed: 6))
    var round = try await service.startRound(DrawFilters())
    XCTAssertEqual(visits.reads, 1)

    round = try service.redraw(round)
    round = try service.skip(round.current, in: round)
    _ = service.leftOut(round)

    XCTAssertEqual(visits.reads, 1)
  }

  func testAWouldNotReturnPlaceNeverComesOutInARound() async throws {
    let visits = FakeVisits()
    visits.recorded = [visit("no", wouldReturn: .no)]
    let service = DrawService(
      places: FakePlaces([place("no", .bar), place("a", .bar), place("b", .bar)]),
      visits: visits, location: FakeLocation(), random: SeededRandomNumberGenerator(seed: 12))

    var round = try await service.startRound(DrawFilters())
    round = try service.redraw(round)

    XCTAssertFalse(round.shownIds.contains("no"))
    XCTAssertEqual(Set(round.shownIds), ["a", "b"])
  }

  // MARK: - Fixtures

  private func makeRound(ids: [String], current: String) -> DrawRound {
    let candidates = ids.map { DrawCandidate(place: place($0, .bar)) }
    return DrawRound(
      filters: DrawFilters(), candidates: candidates,
      current: candidates.first { $0.id == current }!, reason: "r", shownIds: [current])
  }

  private func place(
    _ id: String, _ cuisine: Cuisine, at coordinate: Coordinate? = nil, archived: Bool = false
  ) -> SavedPlace {
    SavedPlace(
      id: id, name: "Lugar \(id)", cuisine: cuisine, latitude: coordinate?.latitude,
      longitude: coordinate?.longitude, archived: archived)
  }

  private func visit(_ placeId: String, wouldReturn: WouldReturn?) -> PlaceVisit {
    PlaceVisit(
      id: "v-\(placeId)", restaurantId: placeId, restaurantName: placeId, cuisine: .bar,
      date: .now - 86_400, recordedAt: .now - 86_400, rating: 3, wouldReturn: wouldReturn)
  }
}
