//
//  V2ReviewPromptRulesTests.swift
//  ChooseThereTests
//
//  When the system review request is made (BR25.1, BR25.2).
//

import XCTest

@testable import ChooseThere

final class V2ReviewPromptRulesTests: XCTestCase {
  private let now = Date(timeIntervalSince1970: 1_800_000_000)
  private let day: TimeInterval = 86_400

  private func input(
    saved: Bool = true, rating: Int = 5, highCount: Int = 3, onboardingDone: Bool = true,
    inFlow: Bool = false, version: String = "2.0", state: ReviewPromptState = .init()
  ) -> ReviewPromptInput {
    ReviewPromptInput(
      saved: saved, rating: rating, highRatedVisits: highCount, onboardingDone: onboardingDone,
      inFlow: inFlow, currentVersion: version, now: now, state: state)
  }

  private func decide(_ input: ReviewPromptInput) -> ReviewDecision {
    ReviewPromptRules.decide(input)
  }

  // MARK: - One case per reason, in order

  func testAnEligibleVisitRequests() {
    XCTAssertEqual(decide(input()), .request)
  }

  func testSaveFailedComesFirst() {
    XCTAssertEqual(decide(input(saved: false)), .skip(.saveFailed))
  }

  func testALowRatingSkips() {
    XCTAssertEqual(decide(input(rating: 3)), .skip(.lowRating))
    XCTAssertEqual(decide(input(rating: 1)), .skip(.lowRating))
    XCTAssertEqual(decide(input(rating: 4)), .request)
  }

  func testTooFewHighVisitsSkips() {
    XCTAssertEqual(decide(input(highCount: 2)), .skip(.belowThreshold))
    XCTAssertEqual(decide(input(highCount: 0)), .skip(.belowThreshold))
    XCTAssertEqual(decide(input(highCount: 3)), .request)
  }

  func testFirstRunPendingSkips() {
    XCTAssertEqual(decide(input(onboardingDone: false)), .skip(.firstRunPending))
  }

  func testAFlowInProgressSkips() {
    XCTAssertEqual(decide(input(inFlow: true)), .skip(.inFlow))
  }

  func testTheSameVersionAlreadyAskedSkips() {
    let state = ReviewPromptState(lastPromptedVersion: "2.0", lastPromptedAt: now - 200 * day)
    XCTAssertEqual(decide(input(state: state)), .skip(.alreadyAskedThisVersion))
  }

  func testAskedRecentlySkips() {
    let state = ReviewPromptState(lastPromptedVersion: "1.9", lastPromptedAt: now - 30 * day)
    XCTAssertEqual(decide(input(state: state)), .skip(.askedRecently))
  }

  func testTheFirstReasonInOrderWins() {
    XCTAssertEqual(decide(input(rating: 2, inFlow: true)), .skip(.lowRating))
    XCTAssertEqual(decide(input(saved: false, rating: 1, highCount: 0)), .skip(.saveFailed))
    XCTAssertEqual(
      decide(input(onboardingDone: false, inFlow: true)), .skip(.firstRunPending))
    let state = ReviewPromptState(lastPromptedVersion: "2.0", lastPromptedAt: now - 10 * day)
    XCTAssertEqual(decide(input(state: state)), .skip(.alreadyAskedThisVersion))
  }

  // MARK: - Examples

  func testTheThirdHighVisitAsksAndAThreeDoesNot() {
    XCTAssertEqual(decide(input(rating: 4, highCount: 3)), .request)
    XCTAssertEqual(decide(input(rating: 3, highCount: 3)), .skip(.lowRating))
  }

  func testEditingATwoIntoAFiveWithTwoHighOnesAsks() {
    // Two others were already high; the edited one makes three.
    XCTAssertEqual(decide(input(rating: 5, highCount: 3)), .request)
  }

  func testAFourthHighVisitInTheSameVersionDoesNotAsk() {
    let state = ReviewPromptState(lastPromptedVersion: "2.0", lastPromptedAt: now - 5 * day)
    XCTAssertEqual(decide(input(highCount: 4, state: state)), .skip(.alreadyAskedThisVersion))
  }

  func testANewVersionAsksAfterAHundredDaysButNotAfterThirty() {
    let hundred = ReviewPromptState(lastPromptedVersion: "1.4", lastPromptedAt: now - 100 * day)
    let thirty = ReviewPromptState(lastPromptedVersion: "1.4", lastPromptedAt: now - 30 * day)
    XCTAssertEqual(decide(input(state: hundred)), .request)
    XCTAssertEqual(decide(input(state: thirty)), .skip(.askedRecently))
  }

  // MARK: - Clock edges

  func testADateInTheFutureIsRecent() {
    let state = ReviewPromptState(lastPromptedVersion: "1.4", lastPromptedAt: now + 10 * day)
    XCTAssertEqual(decide(input(state: state)), .skip(.askedRecently))
  }

  func testExactlyNinetyDaysAsks() {
    let state = ReviewPromptState(lastPromptedVersion: "1.4", lastPromptedAt: now - 90 * day)
    XCTAssertEqual(decide(input(state: state)), .request)
  }

  func testJustUnderNinetyDaysDoesNotAsk() {
    let state = ReviewPromptState(
      lastPromptedVersion: "1.4", lastPromptedAt: now - (89 * day + 23 * 3600))
    XCTAssertEqual(decide(input(state: state)), .skip(.askedRecently))
  }

  func testNoVersionWithADateStillCountsAsRecent() {
    let state = ReviewPromptState(lastPromptedVersion: nil, lastPromptedAt: now - 30 * day)
    XCTAssertEqual(decide(input(state: state)), .skip(.askedRecently))
  }

  func testAnEmptyVersionWithNoDateIsNeverAsked() {
    let state = ReviewPromptState(lastPromptedVersion: "", lastPromptedAt: nil)
    XCTAssertEqual(decide(input(state: state)), .request)
  }

  // MARK: - Log names and constants

  func testLogNames() {
    XCTAssertEqual(ReviewDecision.request.logName, "request")
    let names = [
      (ReviewSkipReason.saveFailed, "skip.saveFailed"),
      (.lowRating, "skip.lowRating"),
      (.belowThreshold, "skip.belowThreshold"),
      (.firstRunPending, "skip.firstRunPending"),
      (.inFlow, "skip.inFlow"),
      (.alreadyAskedThisVersion, "skip.alreadyAskedThisVersion"),
      (.askedRecently, "skip.askedRecently"),
    ]
    for (reason, name) in names {
      XCTAssertEqual(ReviewDecision.skip(reason).logName, name)
    }
  }

  func testTheThresholdsAreTheSpecifiedOnes() {
    XCTAssertEqual(ReviewPromptRules.minimumHighVisits, 3)
    XCTAssertEqual(ReviewPromptRules.highRating, 4)
    XCTAssertEqual(ReviewPromptRules.respite, 90 * day)
  }

  // MARK: - Speed, off the main actor

  func testTenThousandDecisionsAreFastOffTheMainActor() async {
    let subject = input()
    let elapsed = await Task.detached { () -> Duration in
      let clock = ContinuousClock()
      return clock.measure {
        for _ in 0..<10_000 { _ = ReviewPromptRules.decide(subject) }
      }
    }.value
    let (seconds, attoseconds) = elapsed.components
    let average = (Double(seconds) + Double(attoseconds) / 1e18) / 10_000
    XCTAssertLessThan(average, 0.001)
  }
}
