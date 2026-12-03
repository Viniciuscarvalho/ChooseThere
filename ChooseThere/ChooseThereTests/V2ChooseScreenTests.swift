//
//  V2ChooseScreenTests.swift
//  ChooseThereTests
//
//  State behind the choosing and result screens of the second slice: remembered context,
//  empty states, "Perto de mim", re-draw, "Não hoje", "Os que saíram" and "Salvar"
//  (BR11.1 to BR11.5, BR12.3, BR13.3, BR14, BR15.1).
//

import Observation
import Synchronization
import XCTest

@testable import ChooseThere

@MainActor
final class V2ChooseScreenTests: XCTestCase {
  private let here = Coordinate(latitude: -23.5503, longitude: -46.6339)

  // MARK: - Remembered context (BR11.4)

  func testSourceDistanceAndCompanyAreRememberedAndUsedByTheDraw() async {
    let settings = FakeSettings()
    let model = makeSortear(places: [place("a", .bar)], settings: settings)
    await model.start()

    model.setSource(.nearby)
    model.setDistance(.km10)
    model.setCompany(.duo)

    XCTAssertEqual(settings.current.lastSource, .nearby)
    XCTAssertEqual(settings.current.lastDistance, .km10)
    XCTAssertEqual(settings.current.lastCompany, .duo)
    XCTAssertEqual(model.filters.source, .nearby)
    XCTAssertEqual(model.filters.distance, .km10)

    let reopened = makeSortear(places: [place("a", .bar)], settings: settings)
    XCTAssertEqual(reopened.source, .nearby)
    XCTAssertEqual(reopened.company, .duo)
  }

  func testTheCounterShowsOnlyInTheOwnList() async {
    let model = makeSortear(places: [place("a", .bar), place("b", .bar)])
    await model.start()
    XCTAssertTrue(model.showsCounter)

    model.setSource(.nearby)

    XCTAssertFalse(model.showsCounter)
  }

  // MARK: - Without permission (BR12.3)

  func testWithoutPermissionDistanceAndNearbyAreOffAndTheDrawStillWorksInTheList() async {
    let location = FakeLocation()
    location.authorization = .denied
    let model = makeSortear(places: [place("a", .bar)], location: location)
    await model.start()

    XCTAssertFalse(model.locationAllowed)
    XCTAssertFalse(model.canChooseDistance)
    XCTAssertFalse(model.canChooseNearby)
    XCTAssertTrue(model.canDraw)
  }

  func testNearbyWithoutPermissionNamesTheProblemAndOffersTheSettings() async {
    let location = FakeLocation()
    location.authorization = .denied
    let model = makeSortear(places: [], location: location, nearby: FakeNearby())
    await model.start()
    model.setSource(.nearby)

    await model.draw()

    XCTAssertEqual(model.searchState?.kind, .noLocation)
    XCTAssertNil(model.round)
  }

  // MARK: - Empty states (BR11.1 to BR11.3)

  func testAnEmptyListAndTheOnlyWouldNotReturnAreDifferentStates() async {
    let empty = makeSortear(places: [])
    await empty.start()
    XCTAssertEqual(empty.emptyState?.kind, .emptyList)

    let visits = FakeVisits()
    visits.recorded = [
      PlaceVisit(
        id: "v", restaurantId: "a", restaurantName: "a", cuisine: .bar, date: .now - 86_400,
        recordedAt: .now - 86_400, rating: 2, wouldReturn: .no)
    ]
    let only = makeSortear(places: [place("a", .bar)], visits: visits)
    await only.start()
    XCTAssertEqual(only.emptyState?.kind, .onlyWouldNotReturn)
  }

  func testNearbyFailuresBecomeEmptyStatesAndKeepTheFilters() async {
    let searcher = FakeNearby()
    searcher.error = .searchFailed
    let model = makeSortear(places: [], nearby: searcher)
    await model.start()
    model.setSource(.nearby)
    model.setDistance(.km1)
    model.toggle(.bar)

    await model.draw()

    XCTAssertEqual(model.searchState?.kind, .searchFailed)
    XCTAssertEqual(model.filters.distance, .km1)
    XCTAssertEqual(model.state(of: .bar), .included)
    XCTAssertNil(model.round)

    searcher.error = nil
    searcher.answers = [.bar: [snapshot("Bar Um", at: here)]]
    await model.retry()

    XCTAssertNil(model.searchState)
    XCTAssertEqual(model.round?.current.name, "Bar Um")
  }

  func testNoNearbyResultsIsAZeroResultsState() async {
    let model = makeSortear(places: [], nearby: FakeNearby())
    await model.start()
    model.setSource(.nearby)

    await model.draw()

    XCTAssertEqual(model.searchState?.kind, .zeroResults)
  }

  // MARK: - Result: re-draw, "Não hoje", "Os que saíram" (BR14)

  func testRedrawGivesAnotherPlaceSpendsOneAndResetsWhatBelongedToTheOldOne() async {
    let location = FakeLocation()
    location.travel = TravelTime(minutes: 5, mode: .walking)
    let model = makeResult(count: 4, location: location)
    model.requestTravel()
    await model.travelTask?.value
    model.show()
    let first = model.round.current.id

    await model.redraw()

    XCTAssertNotEqual(model.round.current.id, first)
    XCTAssertEqual(model.redrawsLeft, 2)
    XCTAssertEqual(model.reason, "Você ainda não foi", "the reason is chosen again for the new place")
    XCTAssertFalse(model.boraDone)
    XCTAssertEqual(model.leftOut.map(\.id), [first])
  }

  func testRedrawStopsAtThreeAndWithASinglePlace() async {
    let many = makeResult(count: 6)
    for _ in 0..<5 { await many.redraw() }
    XCTAssertEqual(many.redrawsLeft, 0)
    XCTAssertFalse(many.canRedraw)

    let one = makeResult(count: 1)
    XCTAssertFalse(one.canRedraw)
    XCTAssertEqual(one.redrawsLeft, 0)
  }

  func testNotTodayReplacesTheCurrentAndItNeverComesBack() async {
    let model = makeResult(count: 3)
    let skipped = model.round.current.id

    await model.skipCurrent()

    XCTAssertNotEqual(model.round.current.id, skipped)
    XCTAssertTrue(model.round.skippedIds.contains(skipped))
    XCTAssertFalse(model.leftOut.map(\.id).contains(skipped))
    await model.redraw()
    XCTAssertNotEqual(model.round.current.id, skipped)
  }

  func testChoosingOneOfThoseThatLeftBringsItBack() async {
    let model = makeResult(count: 4)
    let first = model.round.current
    await model.redraw()
    let second = model.round.current.id

    await model.chooseLeftOut(first)

    XCTAssertEqual(model.round.current.id, first.id)
    XCTAssertEqual(model.leftOut.map(\.id), [second])
  }

  // MARK: - Save (BR15.1)

  func testSaveTurnsIntoSavedAndLinksTheResultToTheListedPlace() async {
    let places = FakePlaces([])
    let model = makeResult(
      candidates: [DrawCandidate(id: "m1", result: snapshot("Casa Nova", at: here), source: .nearby, saved: false)],
      places: places)
    XCTAssertFalse(model.isSaved)

    model.save()

    XCTAssertTrue(model.isSaved)
    XCTAssertEqual(places.savedResults.map(\.name), ["Casa Nova"])
    XCTAssertNotNil(model.round.current.snapshot.restaurantId)
    XCTAssertNil(model.alert)
  }

  func testAFailedSaveSaysSoAndKeepsTheButton() async {
    let places = FakePlaces([])
    places.saveError = .writeFailed
    let model = makeResult(
      candidates: [DrawCandidate(id: "m1", result: snapshot("Casa Nova", at: here), source: .nearby, saved: false)],
      places: places)

    model.save()

    XCTAssertFalse(model.isSaved)
    XCTAssertEqual(model.alert, "Não deu para salvar. Tente de novo.")
  }

  func testAPlaceOfTheListIsAlreadySaved() {
    XCTAssertTrue(makeResult(count: 2).isSaved)
  }

  // MARK: - Maps that does not open (BR13.3)

  func testMapsThatDoesNotOpenLeavesNoPendingBoraEvenAfterARedraw() async {
    let visits = FakeVisits()
    let maps = FakeMaps(opens: false)
    let model = makeResult(count: 3, visits: visits, maps: maps)
    await model.redraw()

    await model.bora()

    XCTAssertFalse(model.boraDone)
    XCTAssertNotNil(model.alert)
    XCTAssertEqual(visits.boraPlaces, [])
  }

  // MARK: - Two-person mode (BR23.1, BR23.2)

  /// The settings are read from storage that does not notify, so the model must: without
  /// it "Começar a dois" would not replace "Sortear" on screen.
  func testChangingTheContextNotifiesTheScreen() {
    let model = makeSortear(places: [])
    let fired = Mutex<Set<String>>([])
    withObservationTracking { _ = model.company } onChange: { fired.withLock { _ = $0.insert("company") } }
    withObservationTracking { _ = model.distance } onChange: { fired.withLock { _ = $0.insert("distance") } }
    withObservationTracking { _ = model.source } onChange: { fired.withLock { _ = $0.insert("source") } }
    withObservationTracking { _ = model.drawTitle } onChange: { fired.withLock { _ = $0.insert("title") } }

    model.setCompany(.duo)
    model.setDistance(.km1)
    model.setSource(.nearby)

    XCTAssertEqual(fired.withLock { $0 }, ["company", "distance", "source", "title"])
  }

  func testTheDuoCompanyChangesTheButtonAndIsRemembered() async {
    let settings = FakeSettings()
    let model = makeSortear(places: [place("a", .bar)], settings: settings)
    await model.start()
    XCTAssertEqual(model.drawTitle, "Sortear")
    XCTAssertFalse(model.isDuo)

    model.setCompany(.duo)

    XCTAssertEqual(model.drawTitle, "Começar a dois")
    XCTAssertTrue(model.isDuo)
    let reopened = makeSortear(places: [place("a", .bar)], settings: settings)
    XCTAssertEqual(reopened.drawTitle, "Começar a dois", "remembered as the last context")
  }

  func testStartingDuoOpensAFirstTurnThatIgnoresTheBoardMarks() async throws {
    let model = makeSortear(places: [place("a", .bar), place("b", .japonesa)])
    await model.start()
    model.setCompany(.duo)
    model.setDistance(.km10)
    model.toggle(.bar)

    model.startDuo()

    let duo = try XCTUnwrap(model.duo)
    XCTAssertEqual(duo.turn, .first)
    XCTAssertEqual(duo.turnMarks, DuoMarks(), "the marks of the normal mode do not enter")
    XCTAssertEqual(duo.state(of: .bar), .neutral)
    await duo.refreshCounter()
    XCTAssertEqual(duo.counter?.value, 2)
    XCTAssertNil(model.round, "starting a duo does not draw")
  }

  func testStartingDuoNeedsTheSameConditionsAsDrawingAndOnlyOneAtATime() async {
    let empty = makeSortear(places: [])
    await empty.start()
    empty.setCompany(.duo)
    XCTAssertFalse(empty.canDraw)
    empty.startDuo()
    XCTAssertNil(empty.duo)

    let model = makeSortear(places: [place("a", .bar)])
    await model.start()
    model.setCompany(.duo)
    model.startDuo()
    let first = model.duo
    XCTAssertFalse(model.canDraw, "a duo in progress blocks another")
    model.startDuo()
    XCTAssertTrue(model.duo === first)
  }

  func testCancellingTheDuoGoesBackToTheChoosingScreenStillInDuo() async {
    let model = makeSortear(places: [place("a", .bar)])
    await model.start()
    model.setCompany(.duo)
    model.startDuo()
    model.duo?.toggle(.bar)

    model.duo?.cancel()

    XCTAssertNil(model.duo)
    XCTAssertEqual(model.company, .duo)
    XCTAssertTrue(model.canDraw)
    XCTAssertEqual(model.state(of: .bar), .neutral)
  }

  func testAReminderThatEndsTheRoundAlsoEndsTheDuoAndItsMarks() async {
    let model = makeSortear(places: [place("a", .bar)])
    await model.start()
    model.setCompany(.duo)
    model.startDuo()

    model.finishRound()

    XCTAssertNil(model.duo)
  }

  func testTheDuoTurnOnlyExposesTheMarksOfTheCurrentTurn() async throws {
    let model = makeSortear(places: [place("a", .bar)])
    await model.start()
    model.setCompany(.duo)
    model.startDuo()
    let duo = try XCTUnwrap(model.duo)
    duo.toggle(.bar)
    XCTAssertEqual(duo.cravingStates, [.bar: .included])

    duo.finishFirstTurn()
    XCTAssertEqual(duo.cravingStates, [:])
    duo.passPhone()
    XCTAssertEqual(duo.cravingStates, [:])
  }

  // MARK: - Fixtures

  private func makeSortear(
    places: [SavedPlace], location: FakeLocation? = nil, settings: FakeSettings = FakeSettings(),
    visits: FakeVisits = FakeVisits(), nearby: FakeNearby? = nil
  ) -> SortearModel {
    let location = location ?? FakeLocation()
    if location.lastKnownPosition == nil, location.nextPosition == nil {
      location.lastKnownPosition = here
      location.nextPosition = here
    }
    let list = FakePlaces(places)
    return SortearModel(
      places: list,
      draw: DrawService(
        places: list, visits: visits, location: location, settings: settings, nearby: nearby,
        random: SeededRandomNumberGenerator(seed: 5)),
      location: location, settings: settings, visits: visits,
      shuffle: SeededRandomNumberGenerator(seed: 7))
  }

  private func makeResult(
    count: Int = 3, candidates: [DrawCandidate]? = nil, location: FakeLocation = FakeLocation(),
    visits: FakeVisits = FakeVisits(), maps: FakeMaps = FakeMaps(opens: true),
    places: FakePlaces? = nil
  ) -> ResultModel {
    let list =
      candidates
      ?? (0..<count).map {
        DrawCandidate(place: place("p\($0)", .bar, at: Coordinate(latitude: -23.55 + Double($0) / 100, longitude: -46.63)))
      }
    let round = DrawRound(
      filters: DrawFilters(), candidates: list, current: list[0], reason: "Bate com o que você pediu",
      redrawsLeft: list.count > 1 ? DrawRound.redrawLimit : 0, shownIds: [list[0].id])
    let places = places ?? FakePlaces([])
    return ResultModel(
      round: round, visits: visits, location: location,
      draw: DrawService(
        places: places, visits: visits, location: location,
        random: SeededRandomNumberGenerator(seed: 3)),
      maps: maps, places: places)
  }

  private func place(_ id: String, _ cuisine: Cuisine, at coordinate: Coordinate? = nil) -> SavedPlace {
    SavedPlace(
      id: id, name: "Casa \(id)", cuisine: cuisine, latitude: coordinate?.latitude,
      longitude: coordinate?.longitude)
  }

  private func snapshot(_ name: String, at coordinate: Coordinate) -> PlaceSnapshot {
    PlaceSnapshot(
      name: name, latitude: coordinate.latitude, longitude: coordinate.longitude, cuisine: .outros)
  }
}
