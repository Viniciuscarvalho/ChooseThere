//
//  V2VolumeTests.swift
//  ChooseThereTests
//
//  500 places and 1,000 visits: counting stays under 100 ms and the visit list does not
//  read photos (NFR2.3, NFR5.2).
//

import XCTest

@testable import ChooseThere

@MainActor
final class V2VolumeTests: XCTestCase {
  private var root: URL!
  private var store: DataStore!

  override func setUp() async throws {
    try await super.setUp()
    root = FileManager.default.temporaryDirectory
      .appendingPathComponent("V2VolumeTests-\(UUID().uuidString)", isDirectory: true)
    store = try DataStore(applicationSupport: root)
  }

  override func tearDown() async throws {
    store = nil
    try? FileManager.default.removeItem(at: root)
    try await super.tearDown()
  }

  func testTheVisitListDoesNotLoadThePhotosThatStayStored() throws {
    let visits = VisitService(store: store)
    _ = try visits.register(
      VisitDraft(
        place: PlaceSnapshot(restaurantId: "a", name: "Casa A", cuisine: .bar), date: .now,
        rating: 4, photo: Data(repeating: 7, count: 300_000)))

    XCTAssertNil(try visits.visits().first?.photo)
    XCTAssertEqual(try store.read { try $0.visits() }.first?.photo?.count, 300_000)
  }

  func testCountingAndListingStayFastWithTheTargetVolume() throws {
    let places = (0..<500).map { index in
      SavedPlace(
        id: "p\(index)", name: "Lugar \(index)",
        cuisine: Cuisine.allCases[index % Cuisine.allCases.count],
        latitude: -23.55 + Double(index) * 0.0001, longitude: -46.63)
    }
    try store.transaction { context in
      for place in places { try context.upsert(place) }
      for index in 0..<1_000 {
        try context.insert(
          PlaceVisit(
            id: "v\(index)", restaurantId: "p\(index % 500)", restaurantName: "Lugar",
            cuisine: .bar, date: Date(timeIntervalSince1970: Double(index) * 86_400),
            recordedAt: Date(timeIntervalSince1970: Double(index)), rating: 4))
      }
    }
    let filters = DrawFilters(excludedCuisines: [.bar])
    let here = Coordinate(latitude: -23.55, longitude: -46.63)

    var start = ContinuousClock.now
    let candidates = DrawRules.candidates(from: places, filters: filters, position: here)
    XCTAssertLessThan(ContinuousClock.now - start, .milliseconds(100))
    XCTAssertFalse(candidates.isEmpty)

    start = ContinuousClock.now
    let listed = try VisitService(store: store).visits()
    let elapsed = ContinuousClock.now - start
    XCTAssertEqual(listed.count, 1_000)
    XCTAssertLessThan(elapsed, .seconds(1), "reading the list took \(elapsed)")
    print("V2Volume: 1000 visits read in \(elapsed)")
  }
}
