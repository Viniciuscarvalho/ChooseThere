//
//  V2NearbyDrawTests.swift
//  ChooseThereTests
//
//  Drawing in "Perto de mim": offline, failures, stale answers and the same place as one
//  already saved or visited (BR12.3 to BR12.6, NFR9.16, NFR9.17, NFR9.20, NFR9.21).
//

import MapKit
import XCTest

@testable import ChooseThere

@MainActor
final class V2NearbyDrawTests: XCTestCase {
  /// Praça da Sé.
  private let here = Coordinate(latitude: -23.5503, longitude: -46.6339)
  private let nearby = DrawFilters(source: .nearby, distance: .km3)

  // MARK: - Search

  func testOneSearchPerIncludedCravingInParallelAndTheResultsAreMerged() async throws {
    let searcher = FakeNearby()
    searcher.answers = [
      .bar: [result("Bar Um", at: here), result("Bar Dois", at: offset(0.002))],
      .italiana: [result("Cantina", at: offset(0.004)), result("Longe", at: offset(0.5))],
    ]
    let service = makeService(searcher: searcher)
    var filters = nearby
    filters.includedCuisines = [.bar, .italiana]
    filters.distance = .km1

    let round = try await service.startRound(filters)

    XCTAssertEqual(searcher.calls.count, 2)
    XCTAssertEqual(Set(searcher.calls.map(\.term)), [.bar, .italiana])
    XCTAssertTrue(searcher.calls.allSatisfy { $0.radius == 1_000 && $0.limit == 25 })
    XCTAssertEqual(Set(round.candidates.map(\.name)), ["Bar Um", "Bar Dois", "Cantina"])
    XCTAssertTrue(round.candidates.allSatisfy { $0.source == .nearby && !$0.saved })
    XCTAssertEqual(round.candidates.first { $0.name == "Cantina" }?.cuisine, .italiana)
    XCTAssertEqual(round.redrawsLeft, 3)
  }

  func testWithoutAnIncludedCravingOneGeneralSearchAndAnyDistanceIsTenKilometers() async throws {
    let searcher = FakeNearby()
    searcher.answers = [nil: [result("Casa", at: here)]]
    let service = makeService(searcher: searcher)
    var filters = nearby
    filters.distance = .any

    _ = try await service.startRound(filters)

    XCTAssertEqual(searcher.calls.map(\.term), [nil])
    XCTAssertEqual(searcher.calls.first?.radius, 10_000)
  }

  func testAnAvoidedCuisineStaysOutOfTheNearbyResults() async throws {
    let searcher = FakeNearby()
    searcher.answers = [nil: [result("Pizzaria Sol", at: here), result("Casa Verde", at: offset(0.001))]]
    let service = makeService(searcher: searcher)
    var filters = nearby
    filters.excludedCuisines = [.italiana]

    let round = try await service.startRound(filters)

    XCTAssertEqual(round.candidates.map(\.name), ["Casa Verde"])
  }

  func testNoResultsIsNoMatch() async {
    let service = makeService(searcher: FakeNearby())

    let error = await failure { try await service.startRound(self.nearby) }

    XCTAssertEqual(error, .noMatch)
  }

  // MARK: - Without internet or with a failure (BR12.4, BR12.6)

  func testWithoutInternetItDrawsFromTheOwnListWithTheNotice() async throws {
    let searcher = FakeNearby()
    searcher.error = .offline
    let service = makeService(
      places: [place("a", "Casa A", at: here), place("b", "Casa B", at: offset(0.001))],
      searcher: searcher)

    let round = try await service.startRound(nearby)

    XCTAssertTrue(round.usedOwnListBecauseOffline)
    XCTAssertEqual(Set(round.candidates.map(\.id)), ["a", "b"])
    XCTAssertTrue(round.candidates.allSatisfy { $0.source == .myList && $0.saved })
    XCTAssertEqual(round.filters, nearby, "the filters stay as they were")
  }

  func testWithoutInternetAndAnEmptyListItIsOffline() async {
    let searcher = FakeNearby()
    searcher.error = .offline
    let service = makeService(searcher: searcher)

    let error = await failure { try await service.startRound(self.nearby) }

    XCTAssertEqual(error, .offline)
  }

  func testAFailureWithInternetKeepsTheFiltersAndDoesNotRetryByItself() async {
    let searcher = FakeNearby()
    searcher.error = .searchFailed
    let service = makeService(places: [place("a", "Casa A", at: here)], searcher: searcher)

    let error = await failure { try await service.startRound(self.nearby) }

    XCTAssertEqual(error, .searchFailed)
    XCTAssertEqual(searcher.calls.count, 1, "no automatic retry")
  }

  func testWithoutASearchServiceItFails() async {
    let service = makeService(searcher: nil)

    let error = await failure { try await service.startRound(self.nearby) }

    XCTAssertEqual(error, .searchFailed)
  }

  // MARK: - Permission (BR12.3)

  func testWithoutPermissionOrPositionNothingIsSearched() async {
    let searcher = FakeNearby()
    let location = FakeLocation()
    location.authorization = .denied
    location.lastKnownPosition = here
    let service = makeService(searcher: searcher, location: location)

    let denied = await failure { try await service.startRound(self.nearby) }

    XCTAssertEqual(denied, .noLocation)
    XCTAssertEqual(searcher.calls.count, 0)

    location.authorization = .authorized
    location.lastKnownPosition = nil
    location.nextPosition = nil
    let silent = await failure { try await service.startRound(self.nearby) }
    XCTAssertEqual(silent, .noLocation)
    XCTAssertEqual(searcher.calls.count, 0)
  }

  func testAFreshPositionIsAskedOnlyWhenThereIsNoKnownOne() async throws {
    let searcher = FakeNearby()
    searcher.answers = [nil: [result("Casa", at: here)]]
    let location = FakeLocation()
    location.nextPosition = here
    let service = makeService(searcher: searcher, location: location)

    _ = try await service.startRound(nearby)

    XCTAssertEqual(location.positionRequests, 1)
  }

  // MARK: - Stale answers (NFR9.20)

  func testAnOlderAnswerIsDroppedWhenANewerSearchStarted() async throws {
    let searcher = FakeNearby()
    searcher.answers = [nil: [result("Casa", at: here)]]
    let gate = TestGate()
    searcher.holdFirstCall = gate
    let service = makeService(searcher: searcher)

    let older = Task { await self.failure { try await service.startRound(self.nearby) } }
    while searcher.calls.isEmpty { await Task.yield() }
    let newer = try await service.startRound(nearby)
    await gate.release()
    let olderError = await older.value

    XCTAssertEqual(olderError, .superseded)
    XCTAssertEqual(newer.current.name, "Casa")
  }

  // MARK: - Same place (BR12.5)

  func testAResultThatIsASavedPlaceTakesTheSourceSuaLista() async throws {
    let searcher = FakeNearby()
    searcher.answers = [nil: [result("Casa do Zé - Centro", at: offset(0.0005))]]
    let service = makeService(places: [place("z", "Casa do Zé", at: here)], searcher: searcher)

    let round = try await service.startRound(nearby)

    XCTAssertEqual(round.current.id, "z")
    XCTAssertEqual(round.current.source, .myList)
    XCTAssertTrue(round.current.saved)
    XCTAssertEqual(round.current.snapshot.restaurantId, "z")
  }

  func testASavedPlaceMarkedWouldNotReturnNeverComesOutByTheSearch() async throws {
    let searcher = FakeNearby()
    searcher.answers = [nil: [result("Casa do Zé", at: offset(0.0005))]]
    let visits = FakeVisits()
    visits.recorded = [visit("z", "Casa do Zé", at: here, wouldReturn: .no)]
    let service = makeService(
      places: [place("z", "Casa do Zé", at: here)], visits: visits, searcher: searcher)

    let error = await failure { try await service.startRound(self.nearby) }

    XCTAssertEqual(error, .onlyWouldNotReturn)
  }

  func testAVisitedPlaceThatWasNeverSavedFollowsTheSameRules() async throws {
    let searcher = FakeNearby()
    searcher.answers = [
      nil: [result("Bar do Chico", at: here), result("Casa Nova", at: offset(0.002))]
    ]
    let visits = FakeVisits()
    visits.recorded = [visit("old", "Bar do Chico", at: here, wouldReturn: .no)]
    let service = makeService(visits: visits, searcher: searcher)

    var winners: Set<String> = []
    for _ in 0..<30 {
      winners.insert(try await service.startRound(nearby).current.name)
    }

    XCTAssertEqual(winners, ["Casa Nova"])
  }

  func testAVisitedPlaceThatCanComeOutKeepsItsHistoryAndIsNotSavedYet() async throws {
    let searcher = FakeNearby()
    searcher.answers = [nil: [result("Bar do Chico", at: here)]]
    let visits = FakeVisits()
    visits.recorded = [visit("old", "Bar do Chico", at: here, rating: 5, wouldReturn: .yes)]
    let settings = FakeSettings()
    settings.current.repeatLimit = 0
    let service = makeService(visits: visits, searcher: searcher, settings: settings)

    let round = try await service.startRound(nearby)

    XCTAssertEqual(round.current.source, .myList)
    XCTAssertFalse(round.current.saved)
    XCTAssertEqual(round.current.snapshot.restaurantId, "old")
    XCTAssertEqual(round.reason, "Você deu nota alta da última vez")
  }

  func testAMapsResultThatIsNotKnownIsNearbyAndNotSaved() async throws {
    let searcher = FakeNearby()
    searcher.answers = [nil: [result("Casa Nova", at: here)]]
    let service = makeService(searcher: searcher)

    let round = try await service.startRound(nearby)

    XCTAssertEqual(round.current.source, .nearby)
    XCTAssertFalse(round.current.saved)
    XCTAssertNil(round.current.snapshot.restaurantId)
    XCTAssertEqual(round.reason, "Você ainda não foi")
  }

  // MARK: - Apple Maps adapter

  func testTheAdapterTellsNoInternetFromAnyOtherFailure() {
    XCTAssertEqual(MapKitNearbySearch.classify(URLError(.notConnectedToInternet)), .offline)
    XCTAssertEqual(MapKitNearbySearch.classify(URLError(.networkConnectionLost)), .offline)
    XCTAssertEqual(MapKitNearbySearch.classify(URLError(.timedOut)), .searchFailed)
    XCTAssertEqual(MapKitNearbySearch.classify(MKError(.serverFailure)), .searchFailed)
    XCTAssertEqual(MapKitNearbySearch.classify(CocoaError(.fileNoSuchFile)), .searchFailed)
  }

  func testTheAdapterKeepsOnlyResultsWithANameAndTakesTheCuisineFromMaps() {
    let cafe = MKMapItem(
      placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: -23.55, longitude: -46.63)))
    cafe.name = "Café Sol"
    cafe.pointOfInterestCategory = .cafe
    let unnamed = MKMapItem(
      placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: -23.55, longitude: -46.63)))
    unnamed.name = "   "

    let snapshot = MapKitNearbySearch.snapshot(from: cafe)

    XCTAssertEqual(snapshot?.name, "Café Sol")
    XCTAssertEqual(snapshot?.cuisine, .cafeteria)
    XCTAssertEqual(snapshot?.latitude ?? 0, -23.55, accuracy: 0.0001)
    XCTAssertNil(MapKitNearbySearch.snapshot(from: unnamed))
  }

  // MARK: - Fixtures

  private func makeService(
    places: [SavedPlace] = [], visits: FakeVisits = FakeVisits(),
    searcher: FakeNearby? = FakeNearby(), location: FakeLocation? = nil,
    settings: FakeSettings? = nil
  ) -> DrawService {
    let location = location ?? FakeLocation()
    if location.lastKnownPosition == nil, location.nextPosition == nil { location.lastKnownPosition = here }
    let settings = settings ?? FakeSettings()
    return DrawService(
      places: FakePlaces(places), visits: visits, location: location, settings: settings,
      nearby: searcher, random: SeededRandomNumberGenerator(seed: 21))
  }

  private func failure<Value>(_ work: () async throws -> Value) async -> DrawError? {
    do {
      _ = try await work()
      return nil
    } catch {
      return error as? DrawError
    }
  }

  private func result(_ name: String, at coordinate: Coordinate) -> PlaceSnapshot {
    PlaceSnapshot(
      name: name, latitude: coordinate.latitude, longitude: coordinate.longitude, cuisine: .outros)
  }

  /// About 111 m per 0.001 degree of latitude.
  private func offset(_ degrees: Double) -> Coordinate {
    Coordinate(latitude: here.latitude + degrees, longitude: here.longitude)
  }

  private func place(_ id: String, _ name: String, at coordinate: Coordinate) -> SavedPlace {
    SavedPlace(
      id: id, name: name, cuisine: .brasileira, latitude: coordinate.latitude,
      longitude: coordinate.longitude)
  }

  private func visit(
    _ id: String, _ name: String, at coordinate: Coordinate, rating: Int = 3,
    wouldReturn: WouldReturn?
  ) -> PlaceVisit {
    PlaceVisit(
      id: "v-\(id)", restaurantId: id, restaurantName: name, latitude: coordinate.latitude,
      longitude: coordinate.longitude, cuisine: .bar, date: .now - 86_400,
      recordedAt: .now - 86_400, rating: rating, wouldReturn: wouldReturn)
  }
}

// MARK: - Fakes shared by the nearby tests

/// Lets a test hold an answer until it says so.
actor TestGate {
  private var isOpen = false
  private var waiters: [CheckedContinuation<Void, Never>] = []

  func wait() async {
    if isOpen { return }
    await withCheckedContinuation { waiters.append($0) }
  }

  func release() {
    isOpen = true
    for waiter in waiters { waiter.resume() }
    waiters = []
  }
}

/// An answer for each craving, a failure or a delay. Never touches the network.
final class FakeNearby: V2NearbySearching, @unchecked Sendable {
  struct Call: Equatable {
    var term: Cuisine?
    var radius: Int
    var limit: Int
  }

  private let lock = NSLock()
  private var _calls: [Call] = []
  var answers: [Cuisine?: [PlaceSnapshot]] = [:]
  var error: DrawError?
  var holdFirstCall: TestGate?

  var calls: [Call] {
    lock.withLock { _calls }
  }

  func search(
    term: Cuisine?, around: Coordinate, radiusMeters: Int, limit: Int
  ) async throws(DrawError) -> [PlaceSnapshot] {
    let index = lock.withLock {
      _calls.append(Call(term: term, radius: radiusMeters, limit: limit))
      return _calls.count
    }
    if index == 1, let holdFirstCall { await holdFirstCall.wait() }
    if let error { throw error }
    return answers[term] ?? []
  }
}
