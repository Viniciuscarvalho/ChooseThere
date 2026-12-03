//
//  V2WantToGoTests.swift
//  ChooseThereTests
//
//  The position of a new place with a time limit, and "Sortear daqui": a draw only from
//  "Quero ir", never a place the person would not return to (BR17.2, BR19.6, NFR2.16,
//  NFR8.4, NFR9.24).
//

import XCTest

@testable import ChooseThere

@MainActor
final class V2WantToGoTests: XCTestCase {
  private struct Boom: Error {}

  private let found = Coordinate(latitude: -23.55, longitude: -46.63)

  // MARK: - Position (BR17.2, NFR2.16)

  func testTheFoundPositionIsReturned() async {
    let found = found
    let resolver = MapKitPositionResolver { _, _, _ in found }

    let position = await resolver.position(address: "Rua A, 1", name: "Casa", city: "São Paulo")

    XCTAssertEqual(position, found)
  }

  func testNothingFoundGivesNoPosition() async {
    let resolver = MapKitPositionResolver { _, _, _ in nil }

    let position = await resolver.position(address: nil, name: "Casa", city: "São Paulo")

    XCTAssertNil(position)
  }

  func testAFailureGivesNoPositionInsteadOfAnError() async {
    let resolver = MapKitPositionResolver { _, _, _ in throw Boom() }

    let position = await resolver.position(address: "Rua A, 1", name: "Casa", city: "São Paulo")

    XCTAssertNil(position)
  }

  func testNoNetworkGivesNoPosition() async {
    let resolver = MapKitPositionResolver { _, _, _ in throw URLError(.notConnectedToInternet) }

    let position = await resolver.position(address: "Rua A, 1", name: "Casa", city: "São Paulo")

    XCTAssertNil(position)
  }

  func testASlowSearchEndsAtTheTimeLimit() async {
    let resolver = MapKitPositionResolver(timeLimit: .milliseconds(50)) { _, _, _ in
      try await Task.sleep(for: .seconds(30))
      return Coordinate(latitude: 1, longitude: 1)
    }

    let start = ContinuousClock.now
    let position = await resolver.position(address: "Rua A, 1", name: "Casa", city: "São Paulo")
    let elapsed = ContinuousClock.now - start

    XCTAssertNil(position)
    XCTAssertLessThan(elapsed, .seconds(5), "waited \(elapsed)")
  }

  func testTheLimitIsEightSeconds() {
    XCTAssertEqual(MapKitPositionResolver.timeLimit, .seconds(8))
  }

  func testWithoutAddressTheSearchUsesTheNameAndTheCity() async {
    let seen = Seen()
    let resolver = MapKitPositionResolver { name, address, city in
      await seen.record(name: name, address: address, city: city)
      return nil
    }

    _ = await resolver.position(address: "  ", name: "Casa", city: "Campinas")

    let call = await seen.calls.first
    XCTAssertEqual(call?.name, "Casa")
    XCTAssertEqual(call?.address, "")
    XCTAssertEqual(call?.city, "Campinas")
  }

  // MARK: - Sortear daqui (BR19.6, NFR8.4, NFR9.24)

  func testAHundredDrawsStayInsideQueroIrAndSkipTheOnesNotToReturnTo() async throws {
    let places = [
      place("a", wantToGo: true), place("b", wantToGo: true), place("c", wantToGo: true),
      place("d", wantToGo: true),  // would not return
      place("e"), place("f"),
    ]
    let visits = FakeVisits()
    visits.recorded = [visit("d", wouldReturn: .no)]
    let service = service(places, visits: visits)
    var seen: Set<String> = []

    for _ in 0..<100 {
      let round = try await service.startRound(PlacesRules.wantToGoFilters)
      seen.insert(round.current.id)
      XCTAssertTrue(["a", "b", "c"].contains(round.current.id), "drew \(round.current.id)")
      XCTAssertFalse(round.candidates.contains { $0.id == "d" || $0.id == "e" || $0.id == "f" })
    }

    XCTAssertEqual(seen, ["a", "b", "c"], "the draw reaches every eligible place")
  }

  func testTheCounterOfQueroIrFollowsTheSameRules() async throws {
    let places = [
      place("a", wantToGo: true), place("b", wantToGo: true), place("c"),
    ]
    let visits = FakeVisits()
    visits.recorded = [visit("b", wouldReturn: .no)]
    let service = service(places, visits: visits)

    let count = try await service.count(PlacesRules.wantToGoFilters)

    XCTAssertEqual(count.value, 1)
  }

  func testWhenAllMarkedOnesAreNotToReturnToTheAnswerSaysSo() async {
    let places = [place("a", wantToGo: true), place("b")]
    let visits = FakeVisits()
    visits.recorded = [visit("a", wouldReturn: .no)]
    let service = service(places, visits: visits)

    do {
      _ = try await service.startRound(PlacesRules.wantToGoFilters)
      XCTFail("should not draw")
    } catch {
      XCTAssertEqual(error, .onlyWouldNotReturn)
    }
  }

  func testNoMarkedPlaceIsNoMatchAndNeverDrawsOutsideTheMarks() async {
    let service = service([place("a"), place("b")], visits: FakeVisits())

    do {
      _ = try await service.startRound(PlacesRules.wantToGoFilters)
      XCTFail("should not draw")
    } catch {
      XCTAssertEqual(error, .noMatch)
    }
  }

  func testDistanceAndCravingsAreIgnoredByTheFilters() async throws {
    let far = SavedPlace(
      id: "far", name: "Longe", cuisine: .japonesa, latitude: -10, longitude: -40,
      wantToGo: true)
    let location = FakeLocation()
    location.lastKnownPosition = Coordinate(latitude: -23.5, longitude: -46.6)
    location.nextPosition = location.lastKnownPosition
    let settings = FakeSettings()
    let service = DrawService(
      places: FakePlaces([far]), visits: FakeVisits(), location: location, settings: settings,
      random: SeededRandomNumberGenerator(seed: 3))

    let round = try await service.startRound(PlacesRules.wantToGoFilters)

    XCTAssertEqual(round.current.id, "far")
  }

  // MARK: - Fixtures

  private actor Seen {
    struct Call { var name: String, address: String, city: String }
    private(set) var calls: [Call] = []
    func record(name: String, address: String, city: String) {
      calls.append(Call(name: name, address: address, city: city))
    }
  }

  private func service(_ places: [SavedPlace], visits: FakeVisits) -> DrawService {
    let settings = FakeSettings()
    settings.current.repeatLimit = 0
    return DrawService(
      places: FakePlaces(places), visits: visits, location: FakeLocation(), settings: settings,
      random: SeededRandomNumberGenerator(seed: 21))
  }

  private func place(_ id: String, wantToGo: Bool = false) -> SavedPlace {
    SavedPlace(id: id, name: "Lugar \(id)", cuisine: .bar, wantToGo: wantToGo)
  }

  private func visit(_ placeId: String, wouldReturn: WouldReturn?) -> PlaceVisit {
    let date = Date.now - 86_400 * 30
    return PlaceVisit(
      id: "v-\(placeId)", restaurantId: placeId, restaurantName: placeId, cuisine: .bar,
      date: date, recordedAt: date, rating: 2, wouldReturn: wouldReturn)
  }
}
