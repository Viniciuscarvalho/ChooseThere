//
//  V2ReviewPromptCoordinatorTests.swift
//  ChooseThereTests
//
//  The delayed decision after a saved visit (BR25.4, NFR9.50, NFR9.52, NFR9.58).
//

import XCTest

@testable import ChooseThere

@MainActor
final class V2ReviewPromptCoordinatorTests: XCTestCase {
  private let now = Date(timeIntervalSince1970: 1_800_000_000)

  // MARK: - Doubles

  private final class Events {
    var log: [String] = []
  }

  private final class Visits: VisitRecording {
    var high: Result<Int, DataStoreError> = .success(3)
    func register(_ draft: VisitDraft) throws(DataStoreError) -> PlaceVisit { throw .writeFailed }
    func pendingBora() throws(DataStoreError) -> PendingBora? { nil }
    func setPendingBora(_ place: PlaceSnapshot) throws(DataStoreError) {}
    func discardPendingBora() throws(DataStoreError) {}
    func visits() throws(DataStoreError) -> [PlaceVisit] { [] }
    func latest(for place: PlaceSnapshot) throws(DataStoreError) -> PlaceVisit? { nil }
    func visits(forRestaurant id: String) throws(DataStoreError) -> [PlaceVisit] { [] }
    func visit(id: String) throws(DataStoreError) -> PlaceVisit? { nil }
    func update(_ visit: PlaceVisit) throws(DataStoreError) {}
    func ratedHighCount(atLeast rating: Int) throws(DataStoreError) -> Int {
      try high.get()
    }
  }

  private final class Store: ReviewPromptStoring {
    var state = ReviewPromptState()
    var writes: [(String, Date)] = []
    let events: Events
    init(events: Events) { self.events = events }
    func load() -> ReviewPromptState { state }
    func markPrompted(version: String, at date: Date) {
      events.log.append("write")
      writes.append((version, date))
      state = ReviewPromptState(lastPromptedVersion: version, lastPromptedAt: date)
    }
  }

  private final class Requester: ReviewRequesting {
    var result = true
    var calls = 0
    let events: Events
    init(events: Events) { self.events = events }
    func request() async -> Bool {
      events.log.append("request")
      calls += 1
      return result
    }
  }

  /// A sleep that returns at once, or waits until the test lets it go.
  private final class Gate {
    private var waiting: [CheckedContinuation<Void, Error>] = []
    var delays: [Duration] = []
    var holds = false

    func sleep(_ duration: Duration) async throws {
      delays.append(duration)
      guard holds else { return }
      try await withCheckedThrowingContinuation { waiting.append($0) }
    }

    /// Lets the tasks under test reach the sleep. `expected` is how many will wait.
    func waitForSleepers(_ expected: Int = 1) async {
      while waiting.count < expected { await Task.yield() }
    }

    func release() {
      let all = waiting
      waiting = []
      for continuation in all { continuation.resume() }
    }
  }

  private var events: Events!
  private var visits: Visits!
  private var store: Store!
  private var requester: Requester!
  private var gate: Gate!
  private var router: ReminderRouter!
  private var onboardingDone = true

  override func setUp() async throws {
    try await super.setUp()
    events = Events()
    visits = Visits()
    store = Store(events: events)
    requester = Requester(events: events)
    gate = Gate()
    router = ReminderRouter()
    onboardingDone = true
  }

  private func makeCoordinator(delay: Duration = .zero) -> ReviewPromptCoordinator {
    let router = router!
    return ReviewPromptCoordinator(
      visits: visits, store: store, requester: requester, currentVersion: "2.0",
      onboardingDone: { [unowned self] in onboardingDone }, now: { [now] in now },
      sleep: { [gate] in try await gate!.sleep($0) }, delay: delay,
      inFlow: { ReviewPromptCoordinator.isInFlow(router) })
  }

  private func visit(rating: Int = 5) -> PlaceVisit {
    PlaceVisit(
      id: "v", restaurantId: "a", restaurantName: "A", cuisine: .bar, date: now, recordedAt: now,
      rating: rating)
  }

  // MARK: - Asking

  func testAnEligibleVisitAsksOnceAndThenWritesTheVersionAndTheDay() async {
    let coordinator = makeCoordinator()
    await coordinator.visitSaved(visit()).value

    XCTAssertEqual(requester.calls, 1)
    XCTAssertEqual(events.log, ["request", "write"])
    XCTAssertEqual(store.writes.first?.0, "2.0")
    XCTAssertEqual(store.writes.first?.1, now)
  }

  func testASkipNeitherAsksNorWrites() async {
    let coordinator = makeCoordinator()
    await coordinator.visitSaved(visit(rating: 3)).value

    XCTAssertEqual(requester.calls, 0)
    XCTAssertTrue(store.writes.isEmpty)
  }

  func testWithoutASceneNothingIsWritten() async {
    requester.result = false
    let coordinator = makeCoordinator()
    await coordinator.visitSaved(visit()).value

    XCTAssertEqual(requester.calls, 1)
    XCTAssertTrue(store.writes.isEmpty)
  }

  func testTheDefaultPauseIsOneSecond() async {
    XCTAssertEqual(ReviewPromptCoordinator.defaultDelay, .seconds(1))
    let coordinator = ReviewPromptCoordinator(
      visits: visits, store: store, requester: requester, currentVersion: "2.0",
      onboardingDone: { true }, sleep: { [gate] in try await gate!.sleep($0) })
    await coordinator.visitSaved(visit()).value
    XCTAssertEqual(gate.delays, [.seconds(1)])
  }

  func testTheStateAlreadyAskedStopsTheSecondRequest() async {
    let coordinator = makeCoordinator()
    await coordinator.visitSaved(visit()).value
    await coordinator.visitSaved(visit()).value
    XCTAssertEqual(requester.calls, 1)
  }

  // MARK: - Waiting, flows and cancelling

  func testAFlowThatOpensDuringThePauseStopsTheRequest() async {
    gate.holds = true
    let coordinator = makeCoordinator(delay: .seconds(1))
    let task = coordinator.visitSaved(visit())
    await gate.waitForSleepers()

    router.isRoundOpen = true
    gate.release()
    await task.value

    XCTAssertEqual(requester.calls, 0)
    XCTAssertTrue(store.writes.isEmpty)
  }

  func testCancellingThePendingDecisionStopsItAndTheNextOneDecidesAgain() async {
    gate.holds = true
    let coordinator = makeCoordinator(delay: .seconds(1))
    let first = coordinator.visitSaved(visit())
    await gate.waitForSleepers()
    coordinator.cancelPending()
    gate.release()
    await first.value
    XCTAssertEqual(requester.calls, 0)

    gate.holds = false
    await coordinator.visitSaved(visit()).value
    XCTAssertEqual(requester.calls, 1)
  }

  func testOnlyOneDecisionWaitsAtATime() async {
    gate.holds = true
    let coordinator = makeCoordinator(delay: .seconds(1))
    let first = coordinator.visitSaved(visit())
    let second = coordinator.visitSaved(visit())
    await gate.waitForSleepers(2)
    gate.release()
    await first.value
    await second.value

    XCTAssertEqual(requester.calls, 1)
  }

  // MARK: - Failures never reach the person

  func testAnUnreadableCountSimplyDoesNotAsk() async {
    visits.high = .failure(.readFailed)
    let coordinator = makeCoordinator()
    await coordinator.visitSaved(visit()).value

    XCTAssertEqual(requester.calls, 0)
    XCTAssertTrue(store.writes.isEmpty)
  }

  func testTooFewHighVisitsDoesNotAsk() async {
    visits.high = .success(2)
    let coordinator = makeCoordinator()
    await coordinator.visitSaved(visit()).value
    XCTAssertEqual(requester.calls, 0)
  }

  // MARK: - What counts as a flow

  func testARoundOrAPendingDestinationIsAFlowButAnOpenFormIsNot() {
    XCTAssertFalse(ReviewPromptCoordinator.isInFlow(router))
    router.isFormOpen = true
    XCTAssertFalse(ReviewPromptCoordinator.isInFlow(router))
    router.isFormOpen = false
    router.isRoundOpen = true
    XCTAssertTrue(ReviewPromptCoordinator.isInFlow(router))
    router.isRoundOpen = false
    router.receive(pendingId: "p")
    XCTAssertTrue(ReviewPromptCoordinator.isInFlow(router))
  }

  func testAnOpenRegisterFormDoesNotBlockTheRequest() async {
    router.isFormOpen = true
    let coordinator = makeCoordinator()
    await coordinator.visitSaved(visit()).value
    XCTAssertEqual(requester.calls, 1)
  }

  func testAnOpenRoundBlocksTheRequest() async {
    router.isRoundOpen = true
    let coordinator = makeCoordinator()
    await coordinator.visitSaved(visit()).value
    XCTAssertEqual(requester.calls, 0)
  }

  func testAPendingReminderDestinationBlocksTheRequest() async {
    router.receive(pendingId: "p")
    let coordinator = makeCoordinator()
    await coordinator.visitSaved(visit()).value
    XCTAssertEqual(requester.calls, 0)
  }

  func testTheFirstRunBlocksTheRequest() async {
    onboardingDone = false
    let coordinator = makeCoordinator()
    await coordinator.visitSaved(visit()).value
    XCTAssertEqual(requester.calls, 0)
  }

  func testTheFlowTestIsReplaceableAfterCreation() async {
    let coordinator = makeCoordinator()
    coordinator.inFlow = { true }
    await coordinator.visitSaved(visit()).value
    XCTAssertEqual(requester.calls, 0)
  }

  // MARK: - Log

  func testTheOnlyThingLoggedIsTheDecisionName() throws {
    let file = V2SourceTree.v2().appendingPathComponent(
      "Presentation/ReviewPromptCoordinator.swift")
    let text = try String(contentsOf: file, encoding: .utf8)
    let calls = text.components(separatedBy: "AppLog.").count - 1
    XCTAssertEqual(calls, 1)
    XCTAssertTrue(text.contains("decision.logName"))
  }
}
