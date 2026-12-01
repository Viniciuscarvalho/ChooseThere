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

  func testTheReasonForNoCandidatesNamesWhatEmptiedTheList() {
    let far = place("far", .bar, at: Coordinate(latitude: -23.6200, longitude: -46.7000))

    XCTAssertEqual(
      DrawRules.emptyReason(places: [far], filters: DrawFilters(distance: .km3), position: here),
      "Nenhum lugar a até 3 km daqui")
    XCTAssertEqual(
      DrawRules.emptyReason(
        places: [far], filters: DrawFilters(distance: .km3, excludedCuisines: [.bar]), position: here),
      "Nenhum lugar bate. Tire uma vontade evitada ou inclua outra")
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

  // MARK: - Fixtures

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
    places.append(place)
  }

  func loadCatalogIfNeeded() async throws(DataStoreError) {
    loads += 1
    if let loadError { throw loadError }
  }
}

@MainActor
final class FakeVisits: VisitRecording {
  var recorded: [PlaceVisit] = []
  var pending: PendingBora?
  var error: DataStoreError?
  private(set) var boraPlaces: [PlaceSnapshot] = []
  private(set) var drafts: [VisitDraft] = []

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
    if let error { throw error }
    return recorded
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
