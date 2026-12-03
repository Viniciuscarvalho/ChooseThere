//
//  V2ReminderTests.swift
//  ChooseThereTests
//
//  The reminder two hours after "Bora" and what its tap opens (BR9.1 to BR9.4). The
//  notification center is a fake: nothing is asked of or scheduled in the system.
//

import XCTest

@testable import ChooseThere

@MainActor
final class V2ReminderTests: XCTestCase {
  private var root: URL!
  private var store: DataStore!
  private var center: FakeNotificationCenter!
  private var reminder: ReminderService!
  private var now = Date(timeIntervalSince1970: 1_800_000_000)

  override func setUp() async throws {
    try await super.setUp()
    root = FileManager.default.temporaryDirectory
      .appendingPathComponent("V2ReminderTests-\(UUID().uuidString)", isDirectory: true)
    store = try DataStore(applicationSupport: root)
    center = FakeNotificationCenter()
    reminder = ReminderService(center: center)
  }

  override func tearDown() async throws {
    store = nil
    center.releaseAll()
    try? FileManager.default.removeItem(at: root)
    try await super.tearDown()
  }

  // MARK: - Scheduling

  func testBoraSchedulesTheApprovedReminderTwoHoursLater() async throws {
    let visits = makeVisits()

    try visits.setPendingBora(snapshot("a"))
    await reminder.scheduling?.value

    let pending = try XCTUnwrap(try visits.pendingBora())
    XCTAssertEqual(
      Array(center.pending.values),
      [
        ReminderRequest(
          identifier: ReminderRules.identifier, title: "Como foi no Casa a?",
          body: "Registre em poucos toques.", pendingId: pending.id, fireAt: now + 7_200)
      ])
  }

  func testANewBoraReplacesTheReminderAndTheDeliveredOne() async throws {
    let visits = makeVisits()
    try visits.setPendingBora(snapshot("a"))
    await reminder.scheduling?.value
    center.deliverAll()

    try visits.setPendingBora(snapshot("b"))
    XCTAssertEqual(center.delivered, [], "the old one leaves before the new one is added")
    await reminder.scheduling?.value

    XCTAssertEqual(center.pending.values.map(\.title), ["Como foi no Casa b?"])
  }

  // MARK: - Cancelling

  func testOnlyRecordingTheSamePlaceCancels() async throws {
    let visits = makeVisits()
    try visits.setPendingBora(snapshot("a"))
    await reminder.scheduling?.value

    _ = try visits.register(draft("b"))
    XCTAssertEqual(center.pending.count, 1, "another place keeps the reminder")

    center.delivered = [ReminderRules.identifier]
    _ = try visits.register(draft("a"))
    XCTAssertEqual(center.pending.count, 0)
    XCTAssertEqual(center.delivered, [])
  }

  func testNotWentAndExpiryCancel() async throws {
    let visits = makeVisits()
    try visits.setPendingBora(snapshot("a"))
    await reminder.scheduling?.value
    try visits.discardPendingBora()
    XCTAssertEqual(center.pending.count, 0)

    try visits.setPendingBora(snapshot("a"))
    await reminder.scheduling?.value
    center.deliverAll()
    now += VisitRules.pendingLifetime
    XCTAssertNil(try visits.pendingBora())
    XCTAssertEqual(center.delivered, [])
  }

  func testErasingTheDataCancels() async throws {
    try makeVisits().setPendingBora(snapshot("a"))
    await reminder.scheduling?.value
    store = nil

    try StoreRecovery.erase(
      applicationSupport: root, settings: FakeSettings(), reminder: reminder)

    XCTAssertEqual(center.pending.count, 0)
  }

  func testAFailedWriteNeitherSchedulesNorCancels() async throws {
    struct DiskFull: Error {}
    try makeVisits().setPendingBora(snapshot("a"))
    await reminder.scheduling?.value
    let failing = VisitService(
      store: try DataStore(applicationSupport: root, save: { _ in throw DiskFull() }),
      reminder: reminder)

    XCTAssertThrowsError(try failing.discardPendingBora())
    XCTAssertThrowsError(try failing.setPendingBora(snapshot("b")))
    XCTAssertThrowsError(try failing.register(draft("a")))
    await reminder.scheduling?.value

    XCTAssertEqual(center.pending.values.map(\.title), ["Como foi no Casa a?"])
  }

  /// The center answers late: what was cancelled or replaced meanwhile must not come back.
  func testALateAnswerNeverBringsBackAnOldReminder() async throws {
    center.holdsNextAdd = true
    reminder.schedule(for: pending("p1", "Casa a"))
    let cancelled = reminder.scheduling
    await center.untilHeld()
    reminder.cancel()
    center.releaseAll()
    await cancelled?.value
    XCTAssertEqual(center.pending.count, 0)

    center.holdsNextAdd = true
    reminder.schedule(for: pending("p1", "Casa a"))
    let replaced = reminder.scheduling
    await center.untilHeld()
    reminder.schedule(for: pending("p2", "Casa b"))
    await reminder.scheduling?.value
    center.releaseAll()
    await replaced?.value
    XCTAssertEqual(center.pending.values.map(\.pendingId), ["p2"])
  }

  // MARK: - Permission and failures

  func testPermissionIsAskedOnlyWhileUndeterminedAndBeforeMaps() async throws {
    center.status = .undetermined
    let maps = FakeMaps(opens: true)
    var askedBeforeMaps: [Int] = []
    maps.onOpen = { [center] in askedBeforeMaps.append(center!.permissionRequests) }
    let draw = makeDraw(makeVisits())

    _ = await BoraFlow.run(snapshot("a"), maps: maps, draw: draw, reminder: reminder)
    _ = await BoraFlow.run(snapshot("a"), maps: maps, draw: draw, reminder: reminder)

    XCTAssertEqual(center.permissionRequests, 1)
    XCTAssertEqual(askedBeforeMaps, [1, 1])
  }

  func testDeniedOrFailingPermissionNeverStopsBora() async throws {
    struct SystemFailure: Error {}
    let visits = makeVisits()
    let draw = makeDraw(visits)
    center.status = .denied
    let denied = await BoraFlow.run(
      snapshot("a"), maps: FakeMaps(opens: true), draw: draw, reminder: reminder)
    XCTAssertEqual(center.permissionRequests, 0)

    center.status = .undetermined
    center.requestError = SystemFailure()
    let failed = await BoraFlow.run(
      snapshot("b"), maps: FakeMaps(opens: true), draw: draw, reminder: reminder)

    XCTAssertEqual([denied, failed], [.registered, .registered])
    XCTAssertEqual(try visits.pendingBora()?.restaurantId, "b")
  }

  func testASchedulerThatFailsOrNeverAnswersDoesNotUndoOrHoldBora() async throws {
    struct SystemFailure: Error {}
    let visits = makeVisits()
    let draw = makeDraw(visits)
    center.addError = SystemFailure()
    let failed = await BoraFlow.run(
      snapshot("a"), maps: FakeMaps(opens: true), draw: draw, reminder: reminder)
    await reminder.scheduling?.value
    XCTAssertEqual(try visits.pendingBora()?.restaurantId, "a")

    center.addError = nil
    center.holdsNextAdd = true
    // Returns while the center still holds the request.
    let held = await BoraFlow.run(
      snapshot("b"), maps: FakeMaps(opens: true), draw: draw, reminder: reminder)

    XCTAssertEqual([failed, held], [.registered, .registered])
    XCTAssertEqual(try visits.pendingBora()?.restaurantId, "b")
    XCTAssertEqual(center.pending.count, 0)
  }

  // MARK: - Tap

  func testTheTapOpensTheRecordOnlyForTheCurrentPending() {
    let current = pending("p1", "Casa a")

    XCTAssertEqual(ReminderRules.pendingToOpen(tapped: "p1", current: current), current)
    XCTAssertNil(ReminderRules.pendingToOpen(tapped: "old", current: current))
    XCTAssertNil(ReminderRules.pendingToOpen(tapped: nil, current: current))
    XCTAssertNil(ReminderRules.pendingToOpen(tapped: "p1", current: nil))
  }

  func testTheDestinationWaitsWhileSomethingIsOpenAndIsTakenOnce() {
    let router = ReminderRouter()
    XCTAssertNil(router.take())

    router.isFormOpen = true
    router.receive(pendingId: "p1")
    XCTAssertNil(router.take(), "an open form keeps what was typed")
    router.isFormOpen = false
    router.isRoundOpen = true
    XCTAssertNil(router.take())
    XCTAssertNotNil(router.destination, "still waiting")

    router.isRoundOpen = false
    XCTAssertEqual(router.take(), ReminderDestination(pendingId: "p1"))
    XCTAssertNil(router.take())
  }

  // MARK: - Fixtures

  private func makeVisits() -> VisitService {
    VisitService(store: store, now: { [unowned self] in now }, reminder: reminder)
  }

  private func makeDraw(_ visits: VisitService) -> DrawService {
    DrawService(places: FakePlaces([]), visits: visits, location: FakeLocation())
  }

  private func snapshot(_ id: String) -> PlaceSnapshot {
    PlaceSnapshot(restaurantId: id, name: "Casa \(id)", cuisine: .bar)
  }

  private func draft(_ id: String) -> VisitDraft {
    VisitDraft(place: snapshot(id), date: now, rating: 4)
  }

  private func pending(_ id: String, _ name: String) -> PendingBora {
    PendingBora(id: id, restaurantId: id, restaurantName: name, cuisine: .bar, createdAt: now)
  }
}

@MainActor
final class FakeNotificationCenter: NotificationCentering {
  var status = NotificationAuthorization.authorized
  var requestError: (any Error)?
  var addError: (any Error)?
  /// The next `add` only returns after `releaseAll()`.
  var holdsNextAdd = false
  private(set) var permissionRequests = 0
  private(set) var pending: [String: ReminderRequest] = [:]
  var delivered: Set<String> = []
  private var waiters: [CheckedContinuation<Void, Never>] = []

  func authorization() async -> NotificationAuthorization {
    status
  }

  func requestAuthorization() async throws {
    permissionRequests += 1
    if let requestError { throw requestError }
    status = .authorized
  }

  func add(_ request: ReminderRequest) async throws {
    if holdsNextAdd {
      holdsNextAdd = false
      await withCheckedContinuation { waiters.append($0) }
    }
    if let addError { throw addError }
    pending[request.identifier] = request
  }

  func removePending(identifier: String) {
    pending[identifier] = nil
  }

  func removeDelivered(identifier: String) {
    delivered.remove(identifier)
  }

  func deliverAll() {
    delivered.formUnion(pending.keys)
    pending = [:]
  }

  func untilHeld() async {
    while waiters.isEmpty { await Task.yield() }
  }

  func releaseAll() {
    waiters.forEach { $0.resume() }
    waiters = []
  }
}
