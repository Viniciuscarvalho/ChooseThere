//
//  V2VisitTests.swift
//  ChooseThereTests
//
//  Pending "Bora" and visit records (BR3.5, BR4, BR5).
//

import XCTest

@testable import ChooseThere

@MainActor
final class V2VisitTests: XCTestCase {
  private var root: URL!
  private var store: DataStore!
  private var now = Date(timeIntervalSince1970: 1_800_000_000)
  private let day: TimeInterval = 86_400

  override func setUp() async throws {
    try await super.setUp()
    root = FileManager.default.temporaryDirectory
      .appendingPathComponent("V2VisitTests-\(UUID().uuidString)", isDirectory: true)
    store = try DataStore(applicationSupport: root)
    try store.transaction { context in
      try context.upsert(
        SavedPlace(
          id: "a", name: "Casa A", cuisine: .japonesa, tags: ["sushi"], latitude: -23.55,
          longitude: -46.63))
      try context.upsert(SavedPlace(id: "b", name: "Bar B", cuisine: .bar))
    }
  }

  override func tearDown() async throws {
    store = nil
    try? FileManager.default.removeItem(at: root)
    try await super.tearDown()
  }

  // MARK: - "Bora"

  func testBoraIsRecordedOnlyAfterMapsOpens() async throws {
    let visits = makeService()
    let maps = FakeMaps(opens: false)
    let draw = DrawService(places: FakePlaces([]), visits: visits, location: FakeLocation())

    let failed = await BoraFlow.run(snapshot("a"), maps: maps, draw: draw)
    XCTAssertEqual(failed, .mapsFailed)
    XCTAssertNil(try visits.pendingBora())

    maps.opens = true
    let registered = await BoraFlow.run(snapshot("a"), maps: maps, draw: draw)
    XCTAssertEqual(registered, .registered)
    XCTAssertEqual(try visits.pendingBora()?.restaurantId, "a")
    XCTAssertEqual(try visits.pendingBora()?.createdAt, now)
  }

  func testAFailedWriteAfterMapsOpenedLeavesNoPending() async throws {
    struct DiskFull: Error {}
    let failing = VisitService(
      store: try DataStore(applicationSupport: root, save: { _ in throw DiskFull() }))
    let draw = DrawService(places: FakePlaces([]), visits: failing, location: FakeLocation())

    let outcome = await BoraFlow.run(snapshot("a"), maps: FakeMaps(opens: true), draw: draw)

    XCTAssertEqual(outcome, .saveFailed)
    XCTAssertNil(try makeService().pendingBora())
  }

  func testANewBoraReplacesThePreviousOne() throws {
    let visits = makeService()
    try visits.setPendingBora(snapshot("a"))
    try visits.setPendingBora(snapshot("b"))

    XCTAssertEqual(try visits.pendingBora()?.restaurantId, "b")
  }

  func testBoraExpiresAfterSevenDaysAndIsDiscarded() throws {
    let visits = makeService()
    try visits.setPendingBora(snapshot("a"))

    now += 7 * day - 60
    XCTAssertNotNil(try visits.pendingBora())
    now += 60
    XCTAssertNil(try visits.pendingBora())
    XCTAssertNil(try store.read { try $0.pendingBora() }, "the expired row is removed")
  }

  func testNaoFuiRemovesThePendingWithoutAVisit() throws {
    let visits = makeService()
    try visits.setPendingBora(snapshot("a"))

    try visits.discardPendingBora()

    XCTAssertNil(try visits.pendingBora())
    XCTAssertEqual(try visits.visits(), [])
  }

  // MARK: - Registering

  func testRegisterSavesThePlaceSnapshotAndEndsThePendingOfThatPlace() throws {
    let visits = makeService()
    try visits.setPendingBora(snapshot("a"))
    var draft = draft("a", rating: 5)
    draft.wouldReturn = .yes
    draft.tags = [.comidaIncrivel]
    draft.comment = "bom"

    let visit = try visits.register(draft)

    XCTAssertEqual(try visits.visits(), [visit])
    XCTAssertEqual(visit.restaurantName, "Casa A")
    XCTAssertEqual(visit.tagsOfPlace, ["sushi"])
    XCTAssertEqual(visit.latitude, -23.55)
    XCTAssertEqual(visit.recordedAt, now)
    XCTAssertNil(try visits.pendingBora())
  }

  /// BR19.3: a visited place leaves "Quero ir" and stays on the list, in the same write.
  func testRegisterTakesThePlaceOutOfQueroIrAndKeepsItOnTheList() throws {
    let places = PlacesService(store: store, settings: FakeSettings())
    try places.setWantToGo(id: "a", true)
    let visits = makeService()

    _ = try visits.register(draft("a", rating: 4))

    let all = try places.all()
    XCTAssertEqual(all.first { $0.id == "a" }?.wantToGo, false)
    XCTAssertEqual(all.count, 2, "the place stays")
  }

  func testRegisteringAPlaceThatWasNotMarkedChangesNothingElse() throws {
    let places = PlacesService(store: store, settings: FakeSettings())
    try places.setWantToGo(id: "b", true)
    let visits = makeService()

    _ = try visits.register(draft("a", rating: 4))

    XCTAssertEqual(try places.all().first { $0.id == "b" }?.wantToGo, true)
  }

  func testRegisteringAnotherPlaceKeepsThePending() throws {
    let visits = makeService()
    try visits.setPendingBora(snapshot("a"))

    _ = try visits.register(draft("b", rating: 3))

    XCTAssertEqual(try visits.pendingBora()?.restaurantId, "a")
  }

  func testInvalidDraftsWriteNothing() throws {
    let visits = makeService()
    var future = draft("a", rating: 4)
    future.date = now + 2 * day
    var unsaved = draft("a", rating: 4)
    unsaved.place.restaurantId = nil

    for invalid in [draft("a", rating: 0), draft("a", rating: 6), future, unsaved] {
      XCTAssertThrowsError(try visits.register(invalid)) {
        XCTAssertEqual($0 as? DataStoreError, .writeFailed)
      }
    }
    XCTAssertEqual(try visits.visits(), [])
  }

  func testAFailedSaveKeepsThePendingAndSavesNoVisit() throws {
    struct DiskFull: Error {}
    try makeService().setPendingBora(snapshot("a"))
    let failing = VisitService(
      store: try DataStore(applicationSupport: root, save: { _ in throw DiskFull() }),
      now: { self.now })

    XCTAssertThrowsError(try failing.register(draft("a", rating: 4)))
    XCTAssertThrowsError(try failing.discardPendingBora())

    XCTAssertEqual(try makeService().visits(), [])
    XCTAssertNotNil(try makeService().pendingBora())
  }

  func testLatestIsTheNewestDayThenTheNewestRecord() throws {
    let visits = makeService()
    var older = draft("a", rating: 5)
    older.date = now - 3 * day
    var firstToday = draft("a", rating: 1)
    firstToday.date = now
    var secondToday = draft("a", rating: 2)
    secondToday.date = now - 60
    let first = try visits.register(firstToday)
    now += 10
    let second = try visits.register(secondToday)
    now += 10
    let third = try visits.register(older)

    XCTAssertEqual(try visits.visits().map(\.id), [second.id, first.id, third.id])
    XCTAssertEqual(try visits.latest(for: snapshot("a"))?.id, second.id)
    XCTAssertNil(try visits.latest(for: snapshot("b")))
  }

  // MARK: - Fixtures

  private func makeService() -> VisitService {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return VisitService(store: store, now: { self.now }, calendar: calendar)
  }

  private func snapshot(_ id: String) -> PlaceSnapshot {
    PlaceSnapshot(
      restaurantId: id, name: id == "a" ? "Casa A" : "Bar B", latitude: id == "a" ? -23.55 : nil,
      longitude: id == "a" ? -46.63 : nil, cuisine: id == "a" ? .japonesa : .bar)
  }

  private func draft(_ id: String, rating: Int) -> VisitDraft {
    VisitDraft(place: snapshot(id), date: now, rating: rating)
  }
}

@MainActor
final class FakeMaps: MapsOpening {
  var opens: Bool
  /// Runs as Maps opens, to check what happened before.
  var onOpen: (() -> Void)?
  private(set) var opened: [PlaceSnapshot] = []

  init(opens: Bool) {
    self.opens = opens
  }

  func open(_ place: PlaceSnapshot) async -> Bool {
    onOpen?()
    opened.append(place)
    return opens
  }
}
