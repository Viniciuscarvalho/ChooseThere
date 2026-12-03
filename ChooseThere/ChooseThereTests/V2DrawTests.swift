//
//  V2DrawTests.swift
//  ChooseThereTests
//
//  Candidates, draw, reason, result data and same-place rules (BR1.4, BR2, BR3).
//

import XCTest

@testable import ChooseThere

@MainActor
final class V2DrawTests: XCTestCase {
  /// Praça da Sé.
  private let here = Coordinate(latitude: -23.5503, longitude: -46.6339)

  // MARK: - Candidates

  func testCandidatesHonorArchivedAndCravings() {
    let places = [
      place("a", .japonesa), place("b", .bar), place("c", .italiana), place("d", .bar, archived: true),
    ]
    func ids(_ included: Set<Cuisine>?, _ excluded: Set<Cuisine> = []) -> [String] {
      DrawRules.candidates(
        from: places,
        filters: DrawFilters(includedCuisines: included, excludedCuisines: excluded),
        position: nil
      ).map(\.id)
    }

    XCTAssertEqual(ids(nil), ["a", "b", "c"])
    XCTAssertEqual(ids(nil, [.bar]), ["a", "c"])
    XCTAssertEqual(ids([.bar, .italiana]), ["b", "c"])
    XCTAssertEqual(ids([]), [], "an empty include set means nothing")
  }

  func testDistanceAppliesOnlyWhenBothPositionsExist() {
    let near = place("near", .bar, at: Coordinate(latitude: -23.5510, longitude: -46.6340))
    let far = place("far", .bar, at: Coordinate(latitude: -23.6200, longitude: -46.7000))
    let unknown = place("unknown", .bar)
    let filters = DrawFilters(distance: .km3)

    XCTAssertEqual(
      DrawRules.candidates(from: [near, far, unknown], filters: filters, position: here).map(\.id),
      ["near", "unknown"])
    XCTAssertEqual(
      DrawRules.candidates(from: [near, far, unknown], filters: filters, position: nil).count, 3)
    XCTAssertEqual(
      DrawRules.candidates(from: [far], filters: DrawFilters(distance: .any), position: here).count, 1)
  }

  func testCravingsCycleAndNoIncludedMeansEverything() {
    XCTAssertEqual(CravingState.neutral.next, .included)
    XCTAssertEqual(CravingState.included.next, .excluded)
    XCTAssertEqual(CravingState.excluded.next, .neutral)

    let onlyExcluded = DrawFilters(marks: [.bar: .excluded, .italiana: .neutral], distance: .km1)
    XCTAssertNil(onlyExcluded.includedCuisines)
    XCTAssertEqual(onlyExcluded.excludedCuisines, [.bar])
    XCTAssertEqual(onlyExcluded.distance, .km1)
    XCTAssertEqual(DrawFilters(marks: [.bar: .included], distance: .km3).includedCuisines, [.bar])
  }

  func testTheEmptyListNamesWhatToLoosen() {
    let far = place("far", .bar, at: Coordinate(latitude: -23.6200, longitude: -46.7000))

    XCTAssertEqual(
      DrawRules.loosen(places: [far], filters: DrawFilters(distance: .km3), position: here),
      LoosenSuggestion(filter: .distance, freed: 1))
    XCTAssertNil(
      DrawRules.loosen(
        places: [far], filters: DrawFilters(distance: .km3, excludedCuisines: [.bar]), position: here),
      "the place stays hidden by the avoided cuisine too")
  }

  // MARK: - Draw

  func testTheInjectedGeneratorDecidesTheWinner() {
    let places = (0..<10).map { place("\($0)", .bar) }
    var first = SeededRandomNumberGenerator(seed: 42)
    var second = SeededRandomNumberGenerator(seed: 42)
    let a = (0..<20).map { _ in DrawRules.pick(from: places, using: &first)?.id }
    let b = (0..<20).map { _ in DrawRules.pick(from: places, using: &second)?.id }

    XCTAssertEqual(a, b)
    XCTAssertGreaterThan(Set(a).count, 1)
    XCTAssertNil(DrawRules.pick(from: [], using: &first))
  }

  func testTheReasonIsTheFirstThatApplies() {
    let travel = TravelTime(minutes: 7, mode: .driving)

    XCTAssertEqual(
      DrawRules.reason(latest: visit(rating: 4), travel: travel), "Você deu nota alta da última vez")
    XCTAssertEqual(DrawRules.reason(latest: nil, travel: travel), "Você ainda não foi")
    XCTAssertEqual(DrawRules.reason(latest: visit(rating: 3), travel: travel), "Fica a 7 minutos")
    XCTAssertEqual(
      DrawRules.reason(latest: visit(rating: 2), travel: nil), "Bate com o que você pediu")
  }

  func testResultShowsOnlyTheDataThatExists() {
    var full = place("a", .hamburguer, at: Coordinate(latitude: -23.5692, longitude: -46.6339))
    full.neighborhood = "Liberdade"

    let details = ResultDetails(
      place: full, position: here, travel: TravelTime(minutes: 7, mode: .driving))
    XCTAssertEqual(details.sourceLine, "Sua lista · Hambúrguer · Liberdade")
    XCTAssertEqual(details.distanceLine, "2,1 km · 7 min de carro")

    let noTravel = ResultDetails(place: full, position: here, travel: nil)
    XCTAssertEqual(noTravel.distanceLine, "2,1 km")

    let noPosition = ResultDetails(place: place("b", .bar), position: nil, travel: nil)
    XCTAssertNil(noPosition.distanceLine)
    XCTAssertEqual(noPosition.sourceLine, "Sua lista · Bar e Boteco")

    XCTAssertEqual(TravelMode(forMeters: 2_000), .walking)
    XCTAssertEqual(TravelMode(forMeters: 2_001), .driving)
  }

  func testSamePlaceNeedsAContainedNameAndLessThan200Meters() {
    func snapshot(_ name: String, _ latitude: Double?) -> PlaceSnapshot {
      PlaceSnapshot(
        name: name, latitude: latitude, longitude: latitude.map { _ in -46.6339 }, cuisine: .bar)
    }
    let bar = snapshot("Bar do Zé", -23.5503)

    XCTAssertTrue(PlaceMatching.isSamePlace(bar, snapshot("BAR DO ZE - Centro", -23.5510)))
    XCTAssertFalse(PlaceMatching.isSamePlace(bar, snapshot("Bar do Zé", -23.5530)), "over 200 m")
    XCTAssertFalse(PlaceMatching.isSamePlace(bar, snapshot("Cantina", -23.5503)))
    XCTAssertFalse(PlaceMatching.isSamePlace(bar, snapshot("Bar do Zé", nil)))
    XCTAssertFalse(PlaceMatching.isSamePlace(bar, snapshot("", -23.5503)))
  }

  // MARK: - DrawService

  func testServiceCountsAndStartsARoundWithOneOfTheCandidates() async throws {
    let places = FakePlaces([place("a", .bar), place("b", .italiana)])
    let service = DrawService(
      places: places, visits: FakeVisits(), location: FakeLocation(),
      random: SeededRandomNumberGenerator(seed: 1))
    let filters = DrawFilters(excludedCuisines: [.italiana])

    let count = try await service.count(filters)
    let round = try await service.startRound(filters)

    XCTAssertEqual(count, DrawCount(value: 1, includesRecents: false))
    XCTAssertEqual(round.current.id, "a")
    XCTAssertEqual(round.candidates.map(\.id), ["a"])
    XCTAssertEqual(round.shownIds, ["a"])
    XCTAssertEqual(round.redrawsLeft, 0)
    XCTAssertEqual(round.reason, "Você ainda não foi")
  }

  func testNoRoundWithoutCandidates() async {
    func error(_ places: FakePlaces) async -> DrawError? {
      let service = DrawService(places: places, visits: FakeVisits(), location: FakeLocation())
      do {
        _ = try await service.startRound(DrawFilters(excludedCuisines: [.bar]))
        return nil
      } catch {
        return error
      }
    }
    let failing = FakePlaces([])
    failing.error = .readFailed

    let empty = await error(FakePlaces([]))
    let noMatch = await error(FakePlaces([place("a", .bar)]))
    let data = await error(failing)

    XCTAssertEqual(empty, .emptyList)
    XCTAssertEqual(noMatch, .noMatch)
    XCTAssertEqual(data, .data(.readFailed))
  }

  /// NFR2.5: the draw uses the position already known and never waits for a new one.
  func testTheRoundUsesTheKnownPositionAndBoraGoesToTheRecorder() async throws {
    let location = FakeLocation()
    location.lastKnownPosition = here
    let far = place("far", .bar, at: Coordinate(latitude: -23.6200, longitude: -46.7000))
    let visits = FakeVisits()
    let service = DrawService(
      places: FakePlaces([far, place("near", .bar, at: here)]), visits: visits, location: location)

    let round = try await service.startRound(DrawFilters(distance: .km3))
    try service.confirmBora(round.current.snapshot)

    XCTAssertEqual(round.current.id, "near")
    XCTAssertEqual(location.positionRequests, 0)
    XCTAssertEqual(visits.boraPlaces.map(\.restaurantId), ["near"])
  }

  // MARK: - Draw with the visits

  func testAHeavierPlaceIsDrawnMoreOftenAndTheSeedStillDecides() {
    let places = [place("light", .bar), place("heavy", .bar)]
    func draws(seed: UInt64) -> [String?] {
      var generator = SeededRandomNumberGenerator(seed: seed)
      return (0..<1_000).map { _ in
        DrawRules.pick(from: places, weight: { $0.id == "heavy" ? 3 : 1 }, using: &generator)?.id
      }
    }

    let first = draws(seed: 7)

    XCTAssertEqual(first, draws(seed: 7))
    // Three out of four, with room for the generator.
    XCTAssertEqual(Double(first.filter { $0 == "heavy" }.count), 750, accuracy: 60)
  }

  func testCountAndRoundDiscountWouldNotReturnAndRecents() async throws {
    let visits = FakeVisits()
    visits.recorded = [
      visit("b", daysAgo: 2, wouldReturn: .no), visit("c", daysAgo: 1),
    ]
    let service = service(
      [place("a", .bar), place("b", .bar), place("c", .bar)], visits: visits, repeatLimit: 1)

    let count = try await service.count(DrawFilters())
    let round = try await service.startRound(DrawFilters())

    XCTAssertEqual(count, DrawCount(value: 1, includesRecents: false))
    XCTAssertEqual(round.candidates.map(\.id), ["a"])
    XCTAssertFalse(round.recentsReleased)
  }

  func testReleasedRecentsAreSaidByTheCountAndTheRound() async throws {
    let visits = FakeVisits()
    visits.recorded = [visit("a", daysAgo: 1, rating: 4)]
    let service = service([place("a", .bar)], visits: visits, repeatLimit: 10)

    let count = try await service.count(DrawFilters())
    let round = try await service.startRound(DrawFilters())

    XCTAssertEqual(count, DrawCount(value: 1, includesRecents: true))
    XCTAssertTrue(round.recentsReleased)
    XCTAssertEqual(round.reason, "Você deu nota alta da última vez")
  }

  func testOnlyWouldNotReturnLeftIsItsOwnError() async throws {
    let visits = FakeVisits()
    visits.recorded = [visit("a", daysAgo: 1, wouldReturn: .no)]
    let service = service([place("a", .bar)], visits: visits)

    let count = try await service.count(DrawFilters())
    var thrown: DrawError?
    do {
      _ = try await service.startRound(DrawFilters())
    } catch {
      thrown = error
    }

    XCTAssertEqual(count, DrawCount(value: 0, includesRecents: false))
    XCTAssertEqual(thrown, .onlyWouldNotReturn)
  }

  /// NFR2.8: a round reads the visits once, however many places there are.
  func testARoundReadsTheVisitsOnceAndAReadFailureStopsIt() async throws {
    let visits = FakeVisits()
    let service = service((0..<5).map { place("\($0)", .bar) }, visits: visits)

    _ = try await service.startRound(DrawFilters())
    XCTAssertEqual(visits.reads, 1)

    visits.error = .readFailed
    var thrown: [DrawError] = []
    do { _ = try await service.count(DrawFilters()) } catch { thrown.append(error) }
    do { _ = try await service.startRound(DrawFilters()) } catch { thrown.append(error) }
    XCTAssertEqual(thrown, [.data(.readFailed), .data(.readFailed)])
  }

  /// NFR8.1: with the repeat limit off, so only the rule under test can exclude.
  func testAPlaceMarkedWouldNotReturnNeverComesOutIn100Draws() async throws {
    let visits = FakeVisits()
    visits.recorded = [visit("no", daysAgo: 1, rating: 5, wouldReturn: .no)]
    let service = service(
      [place("no", .bar), place("a", .bar), place("b", .italiana)], visits: visits)

    var winners: Set<String> = []
    for _ in 0..<100 {
      winners.insert(try await service.startRound(DrawFilters()).current.id)
    }

    XCTAssertEqual(winners, ["a", "b"])
  }

  /// NFR8.2: with the repeat limit off, so both places stay in every draw.
  func testRatingFiveComesOutMoreThanRatingThreeIn1000Draws() async throws {
    let visits = FakeVisits()
    visits.recorded = [
      visit("five", daysAgo: 2, rating: 5, cuisine: .japonesa),
      visit("three", daysAgo: 1, rating: 3, cuisine: .bar),
    ]
    let service = service(
      [place("five", .japonesa), place("three", .bar)], visits: visits)

    var five = 0
    for _ in 0..<1_000 where try await service.startRound(DrawFilters()).current.id == "five" {
      five += 1
    }

    XCTAssertGreaterThan(five, 1_000 - five)
  }

  // MARK: - Fixtures

  /// A fixed seed, and the repeat limit off unless the test is about it.
  private func service(
    _ places: [SavedPlace], visits: FakeVisits, repeatLimit: Int = 0
  ) -> DrawService {
    let settings = FakeSettings()
    settings.current.repeatLimit = repeatLimit
    return DrawService(
      places: FakePlaces(places), visits: visits, location: FakeLocation(), settings: settings,
      random: SeededRandomNumberGenerator(seed: 11))
  }

  private func visit(
    _ placeId: String, daysAgo: Int, rating: Int = 3, wouldReturn: WouldReturn? = nil,
    cuisine: Cuisine = .bar
  ) -> PlaceVisit {
    let date = Date.now - Double(daysAgo) * 86_400
    return PlaceVisit(
      id: "v-\(placeId)-\(daysAgo)", restaurantId: placeId, restaurantName: placeId,
      cuisine: cuisine, date: date, recordedAt: date, rating: rating, wouldReturn: wouldReturn)
  }

  private func place(
    _ id: String, _ cuisine: Cuisine, at coordinate: Coordinate? = nil, archived: Bool = false
  ) -> SavedPlace {
    SavedPlace(
      id: id, name: "Lugar \(id)", cuisine: cuisine, latitude: coordinate?.latitude,
      longitude: coordinate?.longitude, archived: archived)
  }

  private func visit(rating: Int) -> PlaceVisit {
    PlaceVisit(
      id: "v", restaurantId: "a", restaurantName: "A", cuisine: .bar, date: .now,
      recordedAt: .now, rating: rating)
  }
}

// MARK: - Fakes shared by the v2 tests

@MainActor
final class FakePlaces: PlacesProviding {
  var places: [SavedPlace]
  var error: DataStoreError?
  var loadError: DataStoreError?
  private(set) var loads = 0

  init(_ places: [SavedPlace]) {
    self.places = places
  }

  func all() throws(DataStoreError) -> [SavedPlace] {
    if let error { throw error }
    return places
  }

  func save(_ place: SavedPlace) throws(DataStoreError) {
    if let writeError { throw writeError }
    if let index = places.firstIndex(where: { $0.id == place.id }) {
      places[index] = place
    } else {
      places.append(place)
    }
  }

  /// Set to make the edits of a place fail (remove, "Quero ir").
  var writeError: DataStoreError?
  private(set) var removedIds: [String] = []
  fileprivate(set) var markedResults: [PlaceSnapshot] = []
  /// Set to make "Salvar" fail.
  var saveError: DataStoreError?
  private(set) var savedResults: [PlaceSnapshot] = []

  func saveResult(_ result: PlaceSnapshot) throws(DataStoreError) -> SavedPlace {
    if let saveError { throw saveError }
    savedResults.append(result)
    if let same = places.first(where: {
      $0.id == result.restaurantId || PlaceMatching.isSamePlace($0.snapshot, result)
    }) {
      return same
    }
    let place = SavedPlace(
      id: result.restaurantId ?? "maps-\(places.count)", name: result.name,
      cuisine: result.cuisine, address: result.address, latitude: result.latitude,
      longitude: result.longitude, origin: .nearby)
    places.append(place)
    return place
  }

  func loadCatalogIfNeeded() async throws(DataStoreError) {
    loads += 1
    if let loadError { throw loadError }
  }
}

extension FakePlaces: PlacesEditing {
  func remove(id: String) throws(DataStoreError) {
    if let writeError { throw writeError }
    removedIds.append(id)
    places.removeAll { $0.id == id }
  }

  func setWantToGo(id: String, _ value: Bool) throws(DataStoreError) {
    if let writeError { throw writeError }
    guard let index = places.firstIndex(where: { $0.id == id }) else { throw .writeFailed }
    places[index].wantToGo = value
  }

  func markWantToGo(_ place: PlaceSnapshot) throws(DataStoreError) -> SavedPlace {
    if let writeError { throw writeError }
    markedResults.append(place)
    if let index = places.firstIndex(where: {
      $0.id == place.restaurantId || PlaceMatching.isSamePlace($0.snapshot, place)
    }) {
      places[index].wantToGo = true
      return places[index]
    }
    let saved = SavedPlace(
      id: place.restaurantId ?? "maps-\(places.count)", name: place.name, cuisine: place.cuisine,
      address: place.address, latitude: place.latitude, longitude: place.longitude,
      wantToGo: true, origin: .nearby)
    places.append(saved)
    return saved
  }
}

@MainActor
final class FakeVisits: VisitRecording {
  var recorded: [PlaceVisit] = []
  var pending: PendingBora?
  var error: DataStoreError?
  /// Fails only the writes, so a screen can load and then fail to save.
  var writeError: DataStoreError?
  private(set) var boraPlaces: [PlaceSnapshot] = []
  private(set) var drafts: [VisitDraft] = []
  private(set) var updates: [PlaceVisit] = []
  /// How many times the whole list was read.
  private(set) var reads = 0

  func register(_ draft: VisitDraft) throws(DataStoreError) -> PlaceVisit {
    if let error { throw error }
    drafts.append(draft)
    let visit = PlaceVisit(
      id: "v\(recorded.count)", restaurantId: draft.place.restaurantId ?? "",
      restaurantName: draft.place.name, cuisine: draft.place.cuisine, date: draft.date,
      recordedAt: .now, rating: draft.rating)
    recorded.append(visit)
    pending = nil
    return visit
  }

  func pendingBora() throws(DataStoreError) -> PendingBora? {
    if let error { throw error }
    return pending
  }

  func setPendingBora(_ place: PlaceSnapshot) throws(DataStoreError) {
    if let error { throw error }
    boraPlaces.append(place)
  }

  func discardPendingBora() throws(DataStoreError) {
    if let error { throw error }
    pending = nil
  }

  func visits() throws(DataStoreError) -> [PlaceVisit] {
    reads += 1
    if let error { throw error }
    // As the real list: without photos.
    return recorded.map {
      var visit = $0
      visit.photo = nil
      return visit
    }
  }

  func visit(id: String) throws(DataStoreError) -> PlaceVisit? {
    if let error { throw error }
    return recorded.first { $0.id == id }
  }

  func visits(forRestaurant id: String) throws(DataStoreError) -> [PlaceVisit] {
    if let error { throw error }
    return recorded.filter { $0.restaurantId == id }.reversed().map {
      var visit = $0
      visit.photo = nil
      return visit
    }
  }

  func update(_ visit: PlaceVisit) throws(DataStoreError) {
    if let error = writeError ?? error { throw error }
    updates.append(visit)
    if let index = recorded.firstIndex(where: { $0.id == visit.id }) {
      recorded[index] = visit
    }
  }

  func latest(for place: PlaceSnapshot) throws(DataStoreError) -> PlaceVisit? {
    if let error { throw error }
    return recorded.last { $0.restaurantId == place.restaurantId }
  }
}

@MainActor
final class FakeLocation: LocationProviding {
  var authorization = LocationAuthorization.authorized
  var lastKnownPosition: Coordinate?
  var nextPosition: Coordinate?
  var travel: TravelTime?
  private(set) var permissionRequests = 0
  private(set) var positionRequests = 0

  func requestPermission() {
    permissionRequests += 1
  }

  func position() async -> Coordinate? {
    positionRequests += 1
    lastKnownPosition = nextPosition
    return nextPosition
  }

  func travelTime(to: Coordinate) async -> TravelTime? {
    travel
  }
}
