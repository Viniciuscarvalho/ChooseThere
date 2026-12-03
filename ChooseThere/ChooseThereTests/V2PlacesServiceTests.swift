//
//  V2PlacesServiceTests.swift
//  ChooseThereTests
//
//  Removing a place, the "Quero ir" mark and what a visit does to it, all over the real
//  store in a temporary folder (BR18.1, BR19.1 to BR19.3, BR20.2, NFR9.25 to NFR9.27).
//

import XCTest

@testable import ChooseThere

@MainActor
final class V2PlacesServiceTests: XCTestCase {
  private var root: URL!
  private var store: DataStore!
  private var now = Date(timeIntervalSince1970: 1_800_000_000)
  private let day: TimeInterval = 86_400

  private struct DiskFull: Error {}

  override func setUp() async throws {
    try await super.setUp()
    root = FileManager.default.temporaryDirectory
      .appendingPathComponent("V2PlacesServiceTests-\(UUID().uuidString)", isDirectory: true)
    store = try DataStore(applicationSupport: root)
    try store.transaction { context in
      try context.upsert(
        SavedPlace(
          id: "a", name: "Casa A", cuisine: .japonesa, latitude: -23.55, longitude: -46.63,
          wantToGo: true))
      try context.upsert(SavedPlace(id: "b", name: "Bar B", cuisine: .bar))
    }
  }

  override func tearDown() async throws {
    store = nil
    try? FileManager.default.removeItem(at: root)
    try await super.tearDown()
  }

  // MARK: - Remove (BR18.1)

  func testRemovingAPlaceDeletesItAndKeepsItsVisits() throws {
    let visits = makeVisits()
    _ = try visits.register(draft("a", rating: 5))

    try makePlaces().remove(id: "a")

    XCTAssertEqual(try makePlaces().all().map(\.id), ["b"])
    let kept = try visits.visits(forRestaurant: "a")
    XCTAssertEqual(kept.count, 1)
    XCTAssertEqual(kept.first?.restaurantName, "Casa A")
    XCTAssertEqual(kept.first?.latitude, -23.55)
  }

  func testRemovingAnUnknownPlaceChangesNothing() throws {
    XCTAssertNoThrow(try makePlaces().remove(id: "gone"))
    XCTAssertEqual(try makePlaces().all().count, 2)
  }

  /// Fix 13: the picture goes with its place, and only that one.
  func testRemovingAPlaceAlsoRemovesItsPictureAndNoOtherOne() async throws {
    let images = RecordedImageRemoval()
    let places = makePlaces(images: images)

    try places.remove(id: "a")
    await places.imageCleanup?.value

    XCTAssertEqual(images.removed, [["a"]])
  }

  func testAFailedOrUnknownRemovalKeepsThePicture() async throws {
    let images = RecordedImageRemoval()

    let failing = makePlaces(store: try failingStore(), images: images)
    XCTAssertThrowsError(try failing.remove(id: "a"))
    await failing.imageCleanup?.value

    let places = makePlaces(images: images)
    try places.remove(id: "gone")
    await places.imageCleanup?.value

    XCTAssertTrue(images.removed.isEmpty)
  }

  func testAFailedRemovalLeavesThePlaceWhereItWas() throws {
    let failing = makePlaces(store: try failingStore())

    XCTAssertThrowsError(try failing.remove(id: "a")) {
      XCTAssertEqual($0 as? DataStoreError, .writeFailed)
    }

    XCTAssertEqual(try makePlaces().all().map(\.id), ["a", "b"])
  }

  // MARK: - "Quero ir" (BR19.1, BR19.2)

  func testTheMarkTogglesOnAndOffWithoutDuplicating() throws {
    let places = makePlaces()

    try places.setWantToGo(id: "b", true)
    try places.setWantToGo(id: "b", true)
    XCTAssertEqual(try places.all().filter(\.wantToGo).map(\.id), ["a", "b"])

    try places.setWantToGo(id: "a", false)
    XCTAssertEqual(try places.all().filter(\.wantToGo).map(\.id), ["b"])
    XCTAssertEqual(try places.all().count, 2)
  }

  func testMarkingAnUnknownPlaceFails() {
    XCTAssertThrowsError(try makePlaces().setWantToGo(id: "gone", true)) {
      XCTAssertEqual($0 as? DataStoreError, .writeFailed)
    }
  }

  func testAFailedMarkLeavesTheMarkAsItWas() throws {
    let failing = makePlaces(store: try failingStore())

    XCTAssertThrowsError(try failing.setWantToGo(id: "a", false))
    XCTAssertThrowsError(try failing.setWantToGo(id: "b", true))

    XCTAssertEqual(try makePlaces().all().filter(\.wantToGo).map(\.id), ["a"])
  }

  func testMarkingAnAppleMapsPlaceSavesItWithTheMarkInOneWrite() throws {
    let result = PlaceSnapshot(
      restaurantId: nil, name: "Novo Lugar", latitude: -23.5, longitude: -46.6,
      address: "Rua X, 1", cuisine: .italiana)

    let saved = try makePlaces().markWantToGo(result)

    XCTAssertTrue(saved.wantToGo)
    XCTAssertEqual(saved.origin, .nearby)
    XCTAssertEqual(saved.name, "Novo Lugar")
    let stored = try makePlaces().all()
    XCTAssertEqual(stored.count, 3)
    XCTAssertEqual(stored.first { $0.id == saved.id }?.wantToGo, true)
  }

  func testMarkingASamePlaceMarksTheSavedOneAndCreatesNoOther() throws {
    // "Bar B" has no position, so a result with the same name does not match it.
    let samePlace = PlaceSnapshot(
      restaurantId: nil, name: "Casa A Sushi", latitude: -23.5501, longitude: -46.6301,
      cuisine: .japonesa)
    try makePlaces().setWantToGo(id: "a", false)

    let saved = try makePlaces().markWantToGo(samePlace)

    XCTAssertEqual(saved.id, "a")
    XCTAssertEqual(try makePlaces().all().count, 2)
    XCTAssertEqual(try makePlaces().all().first { $0.id == "a" }?.wantToGo, true)
  }

  func testMarkingASavedPlaceByItsIdOnlyMarksIt() throws {
    let saved = try makePlaces().markWantToGo(
      PlaceSnapshot(restaurantId: "b", name: "Bar B", cuisine: .bar))

    XCTAssertEqual(saved.id, "b")
    XCTAssertEqual(try makePlaces().all().first { $0.id == "b" }?.wantToGo, true)
    XCTAssertEqual(try makePlaces().all().count, 2)
  }

  func testAFailedMarkOfAnAppleMapsPlaceSavesNothing() throws {
    let failing = makePlaces(store: try failingStore())

    XCTAssertThrowsError(
      try failing.markWantToGo(
        PlaceSnapshot(restaurantId: nil, name: "Novo", latitude: 1, longitude: 2, cuisine: .bar)))

    XCTAssertEqual(try makePlaces().all().count, 2)
  }

  // MARK: - Registering takes the mark off (BR19.3)

  func testRegisteringAVisitTakesThePlaceOutOfQueroIrAndKeepsItInTheList() throws {
    _ = try makeVisits().register(draft("a", rating: 4))

    let places = try makePlaces().all()
    XCTAssertEqual(places.first { $0.id == "a" }?.wantToGo, false)
    XCTAssertEqual(places.count, 2)
  }

  func testAFailedRegisterKeepsTheMarkAndSavesNoVisit() throws {
    let failing = VisitService(store: try failingStore(), now: { self.now })

    XCTAssertThrowsError(try failing.register(draft("a", rating: 4)))

    XCTAssertEqual(try makePlaces().all().first { $0.id == "a" }?.wantToGo, true)
    XCTAssertEqual(try makeVisits().visits(), [])
  }

  // MARK: - The visits of one place (BR20.2, NFR5.9)

  func testTheVisitsOfOnePlaceAreFilteredByItsIdLatestFirstWithoutPhotos() throws {
    let visits = makeVisits()
    var first = draft("a", rating: 3)
    first.date = now - 5 * day
    first.photo = Data(repeating: 1, count: 1_000)
    _ = try visits.register(first)
    now += 10
    _ = try visits.register(draft("b", rating: 5))
    now += 10
    _ = try visits.register(draft("a", rating: 4))

    let ofA = try visits.visits(forRestaurant: "a")

    XCTAssertEqual(ofA.map(\.rating), [4, 3])
    XCTAssertTrue(ofA.allSatisfy { $0.restaurantId == "a" && $0.photo == nil })
    XCTAssertEqual(try visits.visits(forRestaurant: "none"), [])
  }

  func testAFailedReadOfTheVisitsOfAPlaceSaysSo() throws {
    // A store that cannot open its folder cannot read.
    let unreadable = VisitService(store: ThrowingStore())

    XCTAssertThrowsError(try unreadable.visits(forRestaurant: "a")) {
      XCTAssertEqual($0 as? DataStoreError, .readFailed)
    }
  }

  // MARK: - Fixtures

  private func makePlaces(
    store: (any DataStoring)? = nil, images: (any ImageRemoving)? = nil
  ) -> PlacesService {
    PlacesService(
      store: store ?? self.store, settings: FakeSettings(), catalog: { Data() }, images: images)
  }

  private func makeVisits() -> VisitService {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return VisitService(store: store, now: { self.now }, calendar: calendar)
  }

  private func failingStore() throws -> DataStore {
    try DataStore(applicationSupport: root, save: { _ in throw DiskFull() })
  }

  private func draft(_ id: String, rating: Int) -> VisitDraft {
    VisitDraft(
      place: PlaceSnapshot(
        restaurantId: id, name: id == "a" ? "Casa A" : "Bar B", cuisine: id == "a" ? .japonesa : .bar),
      date: now, rating: rating)
  }
}

/// A store whose reads and writes always fail.
@MainActor
private final class ThrowingStore: DataStoring {
  func transaction(_ work: (DataContext) throws -> Void) throws(DataStoreError) {
    throw .writeFailed
  }

  func read<Value>(_ work: (DataContext) throws -> Value) throws(DataStoreError) -> Value {
    throw .readFailed
  }
}

/// What was asked of the image remover.
final class RecordedImageRemoval: ImageRemoving, @unchecked Sendable {
  private let lock = NSLock()
  private var calls: [[String]] = []

  var removed: [[String]] { lock.withLock { calls } }

  func remove(restaurantIds: [String]) async {
    lock.withLock { calls.append(restaurantIds) }
  }
}
