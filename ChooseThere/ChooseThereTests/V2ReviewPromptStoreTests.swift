//
//  V2ReviewPromptStoreTests.swift
//  ChooseThereTests
//
//  The two local keys behind the review request (BR25.3, NFR1.40).
//

import XCTest

@testable import ChooseThere

@MainActor
final class V2ReviewPromptStoreTests: XCTestCase {
  private var suite: String!
  private var defaults: UserDefaults!

  override func setUp() async throws {
    try await super.setUp()
    suite = "V2ReviewPromptStoreTests-\(UUID().uuidString)"
    defaults = UserDefaults(suiteName: suite)
  }

  override func tearDown() async throws {
    defaults.removePersistentDomain(forName: suite)
    try await super.tearDown()
  }

  func testAnEmptyStoreHasNoState() {
    let state = ReviewPromptStore(defaults: defaults).load()
    XCTAssertNil(state.lastPromptedVersion)
    XCTAssertNil(state.lastPromptedAt)
  }

  func testVersionAndDateAreWrittenAndReadBack() {
    let store = ReviewPromptStore(defaults: defaults)
    let date = Date(timeIntervalSince1970: 1_800_000_000)
    store.markPrompted(version: "2.0", at: date)

    let state = ReviewPromptStore(defaults: defaults).load()
    XCTAssertEqual(state.lastPromptedVersion, "2.0")
    XCTAssertEqual(state.lastPromptedAt, date)
  }

  func testAnUnreadableValueReadsAsAbsent() {
    defaults.set(42, forKey: ReviewKeys.lastPromptedVersion)
    defaults.set("not a date", forKey: ReviewKeys.lastPromptedAt)

    let state = ReviewPromptStore(defaults: defaults).load()
    XCTAssertNil(state.lastPromptedVersion)
    XCTAssertNil(state.lastPromptedAt)
  }

  func testMarkPromptedWritesOnlyTheTwoPrefixedKeys() {
    ReviewPromptStore(defaults: defaults).markPrompted(version: "2.0", at: .now)

    let keys = defaults.dictionaryRepresentation().keys.filter { $0.hasPrefix("v2.") }
    XCTAssertEqual(
      Set(keys), ["v2.review.lastPromptedVersion", "v2.review.lastPromptedAt"])
  }

  func testTheKeysAreTheSpecifiedOnes() {
    XCTAssertEqual(ReviewKeys.lastPromptedVersion, "v2.review.lastPromptedVersion")
    XCTAssertEqual(ReviewKeys.lastPromptedAt, "v2.review.lastPromptedAt")
  }

  func testEraseAndSettingsResetKeepTheKeys() throws {
    ReviewPromptStore(defaults: defaults).markPrompted(version: "2.0", at: .now)
    let settings = SettingsStore(defaults: defaults)
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("V2ReviewPromptStoreTests-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }

    try StoreRecovery.erase(applicationSupport: root, settings: settings)
    settings.update { $0 = AppSettings() }

    let state = ReviewPromptStore(defaults: defaults).load()
    XCTAssertEqual(state.lastPromptedVersion, "2.0")
    XCTAssertNotNil(state.lastPromptedAt)
  }
}
