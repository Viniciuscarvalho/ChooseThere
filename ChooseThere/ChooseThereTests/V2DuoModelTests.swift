//
//  V2DuoModelTests.swift
//  ChooseThereTests
//
//  The state behind the two-person mode: the turns, what each turn shows, the combined
//  draw, the errors in fixed words and what is never stored (BR23.1 to BR23.7).
//

import SwiftUI
import XCTest

@testable import ChooseThere

@MainActor
final class V2DuoModelTests: XCTestCase {
  private let base = DrawFilters(source: .myList, distance: .km3)

  // MARK: - Turns (BR23.2)

  func testTheTurnsGoFirstHandoffSecondResultWithoutGoingBack() async {
    let model = makeModel(places: [place("a", .bar)])
    XCTAssertEqual(model.turn, .first)

    model.finishFirstTurn()
    XCTAssertEqual(model.turn, .handoff)
    XCTAssertEqual(model.handoffTarget, .second)

    model.passPhone()
    XCTAssertEqual(model.turn, .second)

    await model.drawTogether()
    XCTAssertEqual(model.turn, .result)
    XCTAssertNotNil(model.round)
  }

  func testTheActionsOfOneTurnDoNothingInAnother() async {
    let model = makeModel(places: [place("a", .bar)])

    model.passPhone()
    XCTAssertEqual(model.turn, .first, "the handoff is not open")
    await model.drawTogether()
    XCTAssertEqual(model.turn, .first, "the second turn is not open")

    model.finishFirstTurn()
    model.finishFirstTurn()
    XCTAssertEqual(model.turn, .handoff)
    model.toggle(.bar)
    XCTAssertNil(model.turnMarks, "no marks to change at the handoff")
  }

  func testEachTurnShowsOnlyItsOwnMarksAndTheHandoffShowsNone() {
    let model = makeModel(places: [])
    model.toggle(.bar)
    XCTAssertEqual(model.turnMarks, DuoMarks(included: [.bar]))
    XCTAssertEqual(model.state(of: .bar), .included)

    model.finishFirstTurn()
    XCTAssertNil(model.turnMarks)
    XCTAssertEqual(model.state(of: .bar), .neutral)

    model.passPhone()
    XCTAssertEqual(model.turnMarks, DuoMarks(), "the second person starts neutral")
    XCTAssertEqual(model.state(of: .bar), .neutral)
    model.toggle(.japonesa)
    XCTAssertEqual(model.turnMarks, DuoMarks(included: [.japonesa]))
  }

  func testRestartingOpensTheHandoffAndThenANeutralFirstTurn() async {
    let model = makeModel(places: [])
    model.toggle(.bar)
    model.finishFirstTurn()
    model.passPhone()
    model.toggle(.japonesa)
    await model.drawTogether()
    XCTAssertEqual(model.turn, .result)

    model.restart()

    XCTAssertEqual(model.turn, .handoff)
    XCTAssertEqual(model.handoffTarget, .first)
    XCTAssertNil(model.outcome)
    XCTAssertTrue(model.session.firstMarks.isEmpty)
    XCTAssertTrue(model.session.secondMarks.isEmpty)

    model.passPhone()
    XCTAssertEqual(model.turn, .first)
    XCTAssertEqual(model.turnMarks, DuoMarks())
  }

  func testRestartingOnlyWorksFromTheNoMatchScreens() async {
    let model = makeModel(places: [place("a", .bar)])
    model.finishFirstTurn()
    model.passPhone()
    await model.drawTogether()
    XCTAssertNotNil(model.round)

    model.restart()

    XCTAssertEqual(model.turn, .result, "a result is closed, not restarted")
  }

  // MARK: - Leaving (BR23.3)

  func testCancelAtAnyTurnDropsEverythingAndLeaves() {
    for steps in 0...2 {
      var exits = 0
      let model = makeModel(places: [], onExit: { exits += 1 })
      model.toggle(.bar)
      if steps >= 1 { model.finishFirstTurn() }
      if steps >= 2 {
        model.passPhone()
        model.toggle(.japonesa)
      }

      model.cancel()

      XCTAssertEqual(exits, 1)
      XCTAssertTrue(model.session.firstMarks.isEmpty, "step \(steps)")
      XCTAssertTrue(model.session.secondMarks.isEmpty, "step \(steps)")
      XCTAssertNil(model.round)
    }
  }

  func testClosingTheResultDropsTheMarksAndLeaves() async {
    var exits = 0
    let model = makeModel(places: [place("a", .bar)], onExit: { exits += 1 })
    model.toggle(.bar)
    model.finishFirstTurn()
    model.passPhone()
    await model.drawTogether()
    XCTAssertFalse(model.session.firstMarks.isEmpty, "kept while the result is open")

    model.close()

    XCTAssertEqual(exits, 1)
    XCTAssertTrue(model.session.firstMarks.isEmpty)
    XCTAssertNil(model.round)
  }

  // MARK: - Counter (NFR2.18)

  func testTheCounterUsesOnlyTheMarksOfTheCurrentTurn() async {
    let places = [place("a", .bar), place("b", .bar), place("c", .japonesa), place("d", .italiana)]
    let model = makeModel(places: places)

    await model.refreshCounter()
    XCTAssertEqual(model.counter?.value, 4)

    model.toggle(.bar)
    await model.refreshCounter()
    XCTAssertEqual(model.counter?.value, 2)

    model.finishFirstTurn()
    await model.refreshCounter()
    XCTAssertNil(model.counter, "nothing at the handoff")

    model.passPhone()
    await model.refreshCounter()
    XCTAssertEqual(model.counter?.value, 4, "the second turn ignores the first marks")

    model.toggle(.japonesa)
    model.toggle(.japonesa)
    await model.refreshCounter()
    XCTAssertEqual(model.counter?.value, 3)
  }

  func testNearbyHasNoCounterAndNeverAsksForOne() async {
    let stub = StubDraw()
    let model = DuoModel(base: DrawFilters(source: .nearby, distance: .km3), draw: stub)

    await model.refreshCounter()
    model.toggle(.bar)
    await model.refreshCounter()

    XCTAssertFalse(model.showsCounter)
    XCTAssertNil(model.counter)
    XCTAssertTrue(stub.counted.isEmpty)
  }

  func testTheCounterAsksWithTheSourceTheDistanceAndTheTurnMarks() async {
    let stub = StubDraw()
    let model = DuoModel(base: DrawFilters(source: .myList, distance: .km10), draw: stub)
    model.toggle(.bar)
    model.toggle(.arabe)
    model.toggle(.arabe)

    await model.refreshCounter()

    XCTAssertEqual(stub.counted.count, 1)
    let filters = stub.counted[0]
    XCTAssertEqual(filters.distance, .km10)
    XCTAssertEqual(filters.includedCuisines, [.bar])
    XCTAssertEqual(filters.excludedCuisines, [.arabe])
    XCTAssertFalse(filters.onlyWantToGo)
  }

  func testAFailedCountLeavesNoNumber() async {
    let stub = StubDraw()
    stub.countResult = .failure(.data(.readFailed))
    let model = DuoModel(base: base, draw: stub)

    await model.refreshCounter()

    XCTAssertNil(model.counter)
  }

  func testTheCounterOfFiveHundredPlacesIsFast() async {
    let kinds = Cuisine.allCases
    let many = (0..<500).map { place("p\($0)", kinds[$0 % kinds.count]) }
    let model = makeModel(places: many)
    model.toggle(.bar)

    let clock = ContinuousClock()
    let elapsed = await clock.measure { await model.refreshCounter() }

    XCTAssertEqual(model.counter?.value, many.filter { $0.cuisine == .bar }.count)
    XCTAssertLessThan(elapsed, .milliseconds(300))
  }

  func testTheCounterShowsTheNamesOfTheTurnNextToTheNumber() async {
    let stub = StubDraw()
    stub.countResult = .success(DrawCount(value: 2, includesRecents: false))
    stub.names = ["Bar do Zé", "Sushi Sol"]
    let model = DuoModel(base: base, draw: stub)

    await model.refreshCounter()

    XCTAssertEqual(model.counterLabel, "2 lugares na disputa")
    XCTAssertEqual(model.counterNames, ["Bar do Zé", "Sushi Sol"])

    model.finishFirstTurn()
    XCTAssertNil(model.counterLabel, "no number at the handoff")
    XCTAssertTrue(model.counterNames.isEmpty, "no names at the handoff")
  }

  func testTheCounterNamesAreAtMostEightAndAbsentWithNearby() async {
    let stub = StubDraw()
    stub.countResult = .success(DrawCount(value: 12, includesRecents: false))
    stub.names = (0..<12).map { "L\($0)" }
    let model = DuoModel(base: base, draw: stub)
    await model.refreshCounter()
    XCTAssertEqual(model.counterNames.count, 8)

    let nearby = DuoModel(base: DrawFilters(source: .nearby, distance: .km3), draw: stub)
    await nearby.refreshCounter()
    XCTAssertTrue(nearby.counterNames.isEmpty)
    XCTAssertNil(nearby.counterLabel)
  }

  func testTheRealServiceGivesTheNamesOfThePlacesInTheRunning() async throws {
    let model = makeModel(places: [place("a", .bar), place("b", .bar), place("c", .japonesa)])
    model.toggle(.bar)

    await model.refreshCounter()

    XCTAssertEqual(Set(model.counterNames), ["Lugar a", "Lugar b"])
    XCTAssertEqual(model.counter?.value, 2)
  }

  /// Fix 9: an answer asked in one turn never lands in another.
  func testACountThatFinishesAfterTheHandoffIsDropped() async {
    let stub = StubDraw()
    stub.countResult = .success(DrawCount(value: 5, includesRecents: false))
    stub.names = ["Segredo"]
    let release = AsyncGate()
    stub.countGate = { await release.wait() }
    let model = DuoModel(base: base, draw: stub)

    let pending = Task { await model.refreshCounter() }
    await Task.yield()
    model.finishFirstTurn()
    await release.open()
    await pending.value

    XCTAssertNil(model.counter, "the number of the first turn never reaches the handoff")
    XCTAssertTrue(model.counterNames.isEmpty)
  }

  func testACountThatFinishesAfterAMarkChangedIsDropped() async {
    let stub = StubDraw()
    stub.countResult = .success(DrawCount(value: 5, includesRecents: false))
    let release = AsyncGate()
    stub.countGate = { await release.wait() }
    let model = DuoModel(base: base, draw: stub)

    let pending = Task { await model.refreshCounter() }
    await Task.yield()
    model.toggle(.bar)
    await release.open()
    await pending.value

    XCTAssertNil(model.counter, "the old answer is for marks that are gone")
  }

  /// Fix 8: while "Tentar de novo" waits, the screen is never one of the turns.
  func testWhileTryingAgainTheMarksOfTheSecondPersonStayHidden() async {
    let stub = StubDraw()
    stub.startResult = .failure(.searchFailed)
    let model = DuoModel(base: base, draw: stub)
    model.finishFirstTurn()
    model.passPhone()
    model.toggle(.japonesa)
    await model.drawTogether()
    XCTAssertEqual(model.turn, .result)

    let release = AsyncGate()
    stub.startGate = { await release.wait() }
    let retry = Task { await model.retryDraw() }
    await Task.yield()
    await Task.yield()

    XCTAssertTrue(model.isDrawing, "the retry is in flight")
    XCTAssertEqual(model.turn, .result, "never back to the second turn")
    XCTAssertNil(model.turnMarks)
    XCTAssertEqual(model.state(of: .japonesa), .neutral)
    XCTAssertTrue(model.cravingStates.isEmpty)
    XCTAssertEqual(model.outcome, .emptyState(EmptyState(kind: .searchFailed)))

    await release.open()
    await retry.value
    XCTAssertEqual(model.turn, .result)
    XCTAssertFalse(model.isDrawing)
  }

  func testTryingAgainTwiceAtOnceAsksOnlyOnce() async {
    let stub = StubDraw()
    stub.startResult = .failure(.offline)
    let model = DuoModel(base: base, draw: stub)
    model.finishFirstTurn()
    model.passPhone()
    await model.drawTogether()

    let release = AsyncGate()
    stub.startGate = { await release.wait() }
    let first = Task { await model.retryDraw() }
    await Task.yield()
    await model.retryDraw()
    await release.open()
    await first.value

    XCTAssertEqual(stub.started.count, 2, "the draw and one retry")
  }

  // MARK: - Leaving by the system (fix 11)

  func testTheSystemCannotCloseTheCoverDuringTheTurnsOnlyAtTheResult() async {
    let model = makeModel(places: [place("a", .bar)])
    XCTAssertFalse(model.allowsSystemDismiss)
    model.finishFirstTurn()
    XCTAssertFalse(model.allowsSystemDismiss)
    model.passPhone()
    XCTAssertFalse(model.allowsSystemDismiss)
    await model.drawTogether()
    XCTAssertTrue(model.allowsSystemDismiss, "the result closes as it always did")
  }

  func testTheEscapeGestureDuringATurnAnswersInsteadOfDoingNothingAndKeepsTheMarks() {
    var exits = 0
    let model = makeModel(places: [], onExit: { exits += 1 })
    model.toggle(.bar)

    let message = model.escape()

    XCTAssertEqual(message, "Para sair, use Cancelar.")
    XCTAssertEqual(exits, 0)
    XCTAssertEqual(model.turn, .first)
    XCTAssertEqual(model.turnMarks, DuoMarks(included: [.bar]))
  }

  func testTheEscapeGestureAtTheResultClosesIt() async {
    var exits = 0
    let model = makeModel(places: [place("a", .bar)], onExit: { exits += 1 })
    model.finishFirstTurn()
    model.passPhone()
    await model.drawTogether()

    XCTAssertNil(model.escape())
    XCTAssertEqual(exits, 1)
  }

  // MARK: - The draw (BR23.4, BR23.6)

  func testTheDrawUsesTheCombinedFiltersAndTheRoundIsTheNormalOne() async {
    let places = [place("a", .bar), place("b", .japonesa), place("c", .italiana)]
    let model = makeModel(places: places)
    model.toggle(.japonesa)
    model.toggle(.italiana)
    model.finishFirstTurn()
    model.passPhone()
    model.toggle(.japonesa)
    model.toggle(.bar)
    model.toggle(.bar)

    await model.drawTogether()

    let round = try? XCTUnwrap(model.round)
    XCTAssertEqual(round?.filters.includedCuisines, [.japonesa])
    XCTAssertEqual(round?.filters.excludedCuisines, [.bar])
    XCTAssertEqual(round?.current.cuisine, .japonesa)
    XCTAssertEqual(round?.redrawsLeft, 0, "a single candidate leaves no re-draw")
  }

  func testTheSameMarksAreReusedByAnotherDrawOfTheRound() async throws {
    let places = (0..<6).map { place("p\($0)", $0 < 3 ? .japonesa : .bar) }
    let draw = makeDraw(places: places)
    let model = DuoModel(base: base, draw: draw)
    model.toggle(.japonesa)
    model.finishFirstTurn()
    model.passPhone()
    await model.drawTogether()
    let first = try XCTUnwrap(model.round)

    let again = try draw.redraw(first)

    XCTAssertEqual(again.filters, first.filters)
    XCTAssertEqual(again.current.cuisine, .japonesa)
    XCTAssertEqual(model.session.firstMarks, DuoMarks(included: [.japonesa]))
  }

  func testNoCommonCravingNeverDrawsAndSaysTheFixedText() async {
    let stub = StubDraw()
    let model = DuoModel(base: base, draw: stub)
    model.toggle(.bar)
    model.finishFirstTurn()
    model.passPhone()
    model.toggle(.japonesa)

    await model.drawTogether()

    XCTAssertEqual(model.turn, .result)
    XCTAssertEqual(
      model.outcome, .noCommonCraving(DuoMessages.noCommonCraving(.cravingsAndDistance)))
    XCTAssertEqual(stub.started.count, 0, "an empty combination never becomes a draw of everything")
    XCTAssertNil(model.round)
  }

  func testWithoutADistanceLimitTheTextDoesNotAskForMoreDistance() async {
    let stub = StubDraw()
    let model = DuoModel(base: DrawFilters(source: .myList, distance: .any), draw: stub)
    model.toggle(.bar)
    model.finishFirstTurn()
    model.passPhone()
    model.toggle(.japonesa)

    await model.drawTogether()

    XCTAssertEqual(model.outcome, .noCommonCraving(DuoMessages.noCommonCraving(.cravings)))
    XCTAssertEqual(model.outcome?.text?.contains("distância"), false)
  }

  func testAHundredSeededDrawsNeverLeaveTheCombinedWishesNorTheVetoes() async throws {
    var places: [SavedPlace] = []
    for (index, cuisine) in Cuisine.allCases.enumerated() {
      places.append(place("x\(index)", cuisine))
      places.append(place("y\(index)", cuisine))
    }
    let draw = makeDraw(places: places)
    for round in 0..<100 {
      let model = DuoModel(base: base, draw: draw)
      if round.isMultiple(of: 2) {
        for cuisine: Cuisine in [.bar, .japonesa, .italiana] { model.toggle(cuisine) }
        model.finishFirstTurn()
        model.passPhone()
        for cuisine: Cuisine in [.japonesa, .italiana, .hamburguer] { model.toggle(cuisine) }
        model.toggle(.italiana)
        model.toggle(.italiana)
        await model.drawTogether()
        XCTAssertEqual(try XCTUnwrap(model.round).current.cuisine, .japonesa)
      } else {
        model.toggle(.bar)
        model.toggle(.bar)
        model.finishFirstTurn()
        model.passPhone()
        model.toggle(.japonesa)
        model.toggle(.japonesa)
        await model.drawTogether()
        let cuisine = try XCTUnwrap(model.round).current.cuisine
        XCTAssertNotEqual(cuisine, .bar)
        XCTAssertNotEqual(cuisine, .japonesa)
      }
    }
  }

  // MARK: - Errors of the draw (BR23.5)

  func testNoMatchSaysTheFixedTextAndNeverTheSuggestionOfTheNormalMode() async {
    let model = await drawn(error: .noMatch)

    XCTAssertEqual(model.outcome, .noPlace(DuoMessages.noPlace(.cravingsAndDistance)))
    XCTAssertEqual(model.turn, .result)
  }

  func testEachOtherErrorUsesTheScreensOfTheNormalModeWithoutASuggestionByCuisine() async {
    let expected: [(DrawError, EmptyStateKind)] = [
      (.emptyList, .emptyList), (.onlyWouldNotReturn, .onlyWouldNotReturn),
      (.noLocation, .noLocation), (.offline, .offline), (.searchFailed, .searchFailed),
    ]
    for (error, kind) in expected {
      let model = await drawn(error: error)
      XCTAssertEqual(model.outcome, .emptyState(EmptyState(kind: kind)), "\(error)")
      XCTAssertNil(model.round)
    }
  }

  func testASupersededAnswerIsIgnoredAndTheTurnStays() async {
    let model = await drawn(error: .superseded)

    XCTAssertNil(model.outcome)
    XCTAssertEqual(model.turn, .second)
  }

  func testTryingAgainAfterAFailedSearchDrawsWithTheSameMarks() async throws {
    let stub = StubDraw()
    stub.startResult = .failure(.searchFailed)
    let model = DuoModel(base: base, draw: stub)
    model.toggle(.bar)
    model.finishFirstTurn()
    model.passPhone()
    await model.drawTogether()
    XCTAssertEqual(model.outcome, .emptyState(EmptyState(kind: .searchFailed)))

    let candidate = DrawCandidate(place: SavedPlace(id: "a", name: "Lugar a", cuisine: .bar))
    stub.startResult = .success(
      DrawRound(
        filters: DrawFilters(), candidates: [candidate], current: candidate, reason: "x",
        redrawsLeft: 0, shownIds: ["a"]))
    await model.retryDraw()

    XCTAssertNotNil(model.round)
    XCTAssertEqual(model.turn, .result)
    XCTAssertEqual(stub.started.count, 2)
    XCTAssertEqual(stub.started[1], stub.started[0], "the same combined marks")
    XCTAssertEqual(model.session.firstMarks, DuoMarks(included: [.bar]))
  }

  func testTryingAgainOnlyExistsAfterAFailureAndNeverShowsATurn() async {
    let stub = StubDraw()
    let model = DuoModel(base: base, draw: stub)
    model.toggle(.bar)
    model.finishFirstTurn()
    model.passPhone()
    model.toggle(.japonesa)
    await model.drawTogether()
    XCTAssertEqual(model.turn, .result)

    await model.retryDraw()

    XCTAssertEqual(model.turn, .result, "no common craving is restarted, not retried")
    XCTAssertEqual(stub.started.count, 0)

    let offline = StubDraw()
    offline.startResult = .failure(.offline)
    let other = DuoModel(base: base, draw: offline)
    other.toggle(.bar)
    other.finishFirstTurn()
    other.passPhone()
    await other.drawTogether()
    offline.startResult = .failure(.superseded)

    await other.retryDraw()

    XCTAssertEqual(other.turn, .result, "never falls back to showing the marks of a turn")
    XCTAssertEqual(other.outcome, .emptyState(EmptyState(kind: .offline)))
  }

  func testADataErrorShowsTheDrawErrorOfTheNormalMode() async {
    let model = await drawn(error: .data(.readFailed))

    XCTAssertEqual(model.outcome, .failed("Não deu para sortear. Tente de novo."))
  }

  func testNoTextOfAnyOutcomeNamesACuisineOrAPerson() async {
    let errors: [DrawError] = [
      .noMatch, .emptyList, .onlyWouldNotReturn, .noLocation, .offline, .searchFailed,
      .data(.readFailed),
    ]
    for error in errors {
      let model = await drawn(error: error, first: [.bar, .japonesa])
      let text = model.outcome?.text ?? ""
      XCTAssertFalse(text.isEmpty, "\(error)")
      for cuisine in Cuisine.allCases {
        XCTAssertFalse(
          text.range(of: cuisine.displayName, options: [.caseInsensitive, .diacriticInsensitive]) != nil,
          "\(error): \(text)")
      }
      XCTAssertFalse(text.localizedCaseInsensitiveContains("primeira"), text)
      XCTAssertFalse(text.localizedCaseInsensitiveContains("segunda"), text)
    }
  }

  // MARK: - Background (BR23.7)

  func testTheCoverAppliesToTurnsAndHandoffButNotToTheResult() async {
    let model = makeModel(places: [place("a", .bar)])
    model.toggle(.bar)
    XCTAssertFalse(model.isCovered(scenePhase: .active))
    XCTAssertTrue(model.isCovered(scenePhase: .inactive))
    XCTAssertTrue(model.isCovered(scenePhase: .background))

    model.finishFirstTurn()
    XCTAssertTrue(model.isCovered(scenePhase: .background))
    XCTAssertEqual(model.turn, .handoff, "the turn goes on after the app was away")

    model.passPhone()
    XCTAssertTrue(model.isCovered(scenePhase: .inactive))
    XCTAssertEqual(model.turn, .second)

    await model.drawTogether()
    XCTAssertFalse(model.isCovered(scenePhase: .background), "the result has no marks to hide")
    XCTAssertEqual(model.session.firstMarks, DuoMarks(included: [.bar]), "kept in memory")
  }

  // MARK: - Nothing stored (NFR1.24)

  func testAWholeSessionWritesNothingAnywhere() async {
    let settings = FakeSettings()
    let list = FakePlaces([place("a", .bar), place("b", .japonesa)])
    let visits = FakeVisits()
    let draw = DrawService(
      places: list, visits: visits, location: FakeLocation(), settings: settings,
      random: SeededRandomNumberGenerator(seed: 4))
    let model = DuoModel(base: base, draw: draw)

    model.toggle(.bar)
    model.finishFirstTurn()
    model.passPhone()
    model.toggle(.japonesa)
    await model.drawTogether()
    model.close()

    XCTAssertEqual(settings.current, AppSettings())
    XCTAssertEqual(list.places.count, 2)
    XCTAssertTrue(visits.recorded.isEmpty)
    XCTAssertTrue(visits.drafts.isEmpty)
    XCTAssertTrue(visits.boraPlaces.isEmpty)
    XCTAssertTrue(visits.updates.isEmpty)
  }

  // MARK: - Fixtures

  private func makeDraw(places: [SavedPlace]) -> DrawService {
    DrawService(
      places: FakePlaces(places), visits: FakeVisits(), location: FakeLocation(),
      random: SeededRandomNumberGenerator(seed: 11))
  }

  private func makeModel(places: [SavedPlace], onExit: @escaping () -> Void = {}) -> DuoModel {
    DuoModel(base: base, draw: makeDraw(places: places), onExit: onExit)
  }

  /// A model that played both turns and drew against a service that fails with `error`.
  private func drawn(error: DrawError, first: [Cuisine] = []) async -> DuoModel {
    let stub = StubDraw()
    stub.startResult = .failure(error)
    let model = DuoModel(base: base, draw: stub)
    for cuisine in first { model.toggle(cuisine) }
    model.finishFirstTurn()
    model.passPhone()
    await model.drawTogether()
    return model
  }

  private func place(_ id: String, _ cuisine: Cuisine) -> SavedPlace {
    SavedPlace(id: id, name: "Lugar \(id)", cuisine: cuisine)
  }
}

/// A draw service that answers what the test says and records what it was asked.
@MainActor
final class StubDraw: DrawServing {
  var countResult: Result<DrawCount, DrawError> = .success(DrawCount(value: 0, includesRecents: false))
  var startResult: Result<DrawRound, DrawError> = .failure(.noMatch)
  private(set) var counted: [DrawFilters] = []
  private(set) var started: [DrawFilters] = []
  /// The names the preview returns next to the number.
  var names: [String] = []
  /// Suspends a count or a round until the test lets it go.
  var countGate: (() async -> Void)?
  var startGate: (() async -> Void)?

  func count(_ filters: DrawFilters) async throws(DrawError) -> DrawCount {
    counted.append(filters)
    await countGate?()
    return try countResult.get()
  }

  func preview(_ filters: DrawFilters) async throws(DrawError) -> DrawPreview {
    DrawPreview(count: try await count(filters), names: names)
  }

  func startRound(_ filters: DrawFilters) async throws(DrawError) -> DrawRound {
    started.append(filters)
    await startGate?()
    return try startResult.get()
  }

  func redraw(_ round: DrawRound) throws(DrawError) -> DrawRound { throw .noMatch }
  func skip(_ place: DrawCandidate, in round: DrawRound) throws(DrawError) -> DrawRound { throw .noMatch }
  func leftOut(_ round: DrawRound) -> [DrawCandidate] { [] }
  func select(_ place: DrawCandidate, in round: DrawRound) -> DrawRound { round }
  func confirmBora(_ place: PlaceSnapshot) throws(DataStoreError) {}
}

/// Holds a call until the test opens it.
actor AsyncGate {
  private var isOpen = false
  private var waiting: [CheckedContinuation<Void, Never>] = []

  func wait() async {
    if isOpen { return }
    await withCheckedContinuation { waiting.append($0) }
  }

  func open() {
    isOpen = true
    for continuation in waiting { continuation.resume() }
    waiting = []
  }
}
