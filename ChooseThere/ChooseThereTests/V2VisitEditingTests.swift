//
//  V2VisitEditingTests.swift
//  ChooseThereTests
//
//  Reading one visit with its photo and editing it (BR7.1, BR7.2, NFR9.9, NFR9.10).
//

import XCTest

@testable import ChooseThere

@MainActor
final class V2VisitEditingTests: XCTestCase {
  private var root: URL!
  private var store: DataStore!
  private var now = Date(timeIntervalSince1970: 1_800_000_000)
  private let day: TimeInterval = 86_400
  private let photo = Data(repeating: 7, count: 1_000)

  override func setUp() async throws {
    try await super.setUp()
    root = FileManager.default.temporaryDirectory
      .appendingPathComponent("V2VisitEditingTests-\(UUID().uuidString)", isDirectory: true)
    store = try DataStore(applicationSupport: root)
    try store.transaction { context in
      try context.upsert(
        SavedPlace(id: "a", name: "Casa A", cuisine: .japonesa, tags: ["sushi"]))
    }
  }

  override func tearDown() async throws {
    store = nil
    try? FileManager.default.removeItem(at: root)
    try await super.tearDown()
  }

  // MARK: - Reading one visit

  func testOneVisitIsReadByIdWithItsPhoto() throws {
    let visits = makeService()
    let saved = try register(with: visits)
    _ = try register(with: visits)

    XCTAssertEqual(try visits.visit(id: saved.id), saved)
    XCTAssertEqual(try visits.visit(id: saved.id)?.photo, photo)
    XCTAssertNil(try visits.visit(id: "missing"))
  }

  // MARK: - Editing

  func testEditingKeepsIdentityPlaceSnapshotAndRecordedAt() throws {
    let visits = makeService()
    let saved = try register(with: visits)
    now += day

    var edited = saved
    edited.restaurantId = "other"
    edited.restaurantName = "Outro"
    edited.cuisine = .bar
    edited.tagsOfPlace = ["x"]
    edited.latitude = 1
    edited.longitude = 2
    edited.recordedAt = now
    edited.date = saved.date - day
    edited.rating = 2
    edited.wouldReturn = .no
    edited.matched = false
    edited.tags = [.demorou]
    edited.comment = "mudou"
    edited.photo = Data([9])
    try visits.update(edited)

    var expected = saved
    expected.date = saved.date - day
    expected.rating = 2
    expected.wouldReturn = .no
    expected.matched = false
    expected.tags = [.demorou]
    expected.comment = "mudou"
    expected.photo = Data([9])
    XCTAssertEqual(try visits.visit(id: saved.id), expected)
    XCTAssertEqual(try visits.visits().count, 1)
  }

  func testEditingWithoutTouchingThePhotoKeepsIt() throws {
    let visits = makeService()
    let saved = try register(with: visits)

    var edited = try XCTUnwrap(try visits.visit(id: saved.id))
    edited.rating = 5
    try visits.update(edited)

    XCTAssertEqual(try visits.visit(id: saved.id)?.photo, photo)
  }

  func testThePhotoCanBeRemoved() throws {
    let visits = makeService()
    var edited = try register(with: visits)

    edited.photo = nil
    try visits.update(edited)

    XCTAssertNil(try visits.visit(id: edited.id)?.photo)
  }

  func testAFailedEditChangesNothing() throws {
    struct DiskFull: Error {}
    let saved = try register(with: makeService())
    let failing = VisitService(
      store: try DataStore(applicationSupport: root, save: { _ in throw DiskFull() }),
      now: { self.now })

    var edited = saved
    edited.rating = 1
    edited.photo = nil

    XCTAssertThrowsError(try failing.update(edited)) {
      XCTAssertEqual($0 as? DataStoreError, .writeFailed)
    }
    XCTAssertEqual(try makeService().visit(id: saved.id), saved)
  }

  func testAnInvalidEditOrAnUnknownVisitWritesNothing() throws {
    let visits = makeService()
    let saved = try register(with: visits)
    var noRating = saved
    noRating.rating = 0
    var future = saved
    future.date = now + 2 * day
    var unknown = saved
    unknown.id = "missing"

    for invalid in [noRating, future, unknown] {
      XCTAssertThrowsError(try visits.update(invalid)) {
        XCTAssertEqual($0 as? DataStoreError, .writeFailed)
      }
    }
    XCTAssertEqual(try visits.visits().count, 1)
    XCTAssertEqual(try visits.visit(id: saved.id), saved)
  }

  // MARK: - Fixtures

  private func makeService() -> VisitService {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return VisitService(store: store, now: { self.now }, calendar: calendar)
  }

  private func register(with visits: VisitService) throws -> PlaceVisit {
    var draft = VisitDraft(
      place: PlaceSnapshot(restaurantId: "a", name: "Casa A", cuisine: .japonesa), date: now,
      rating: 4)
    draft.wouldReturn = .yes
    draft.comment = "bom"
    draft.photo = photo
    return try visits.register(draft)
  }
}
