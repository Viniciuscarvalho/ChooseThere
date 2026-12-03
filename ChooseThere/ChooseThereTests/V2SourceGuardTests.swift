//
//  V2SourceGuardTests.swift
//  ChooseThereTests
//
//  Source-level restrictions of the launch unit: where StoreKit and the review keys may
//  live, no new network or tracking, and the time signposts (NFR1.35, NFR1.38, NFR2.31,
//  NFR9.59). Reads the source by `#filePath`, without the network.
//

import XCTest

@testable import ChooseThere

/// The folders of the app's source, found from a test file's path.
enum V2SourceTree {
  /// `<repo>/ChooseThere/ChooseThereTests/File.swift` is the shape every test file has.
  static func appRoot(from file: String = #filePath) -> URL {
    URL(fileURLWithPath: file).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("ChooseThere", isDirectory: true)
  }

  static func v2(from file: String = #filePath) -> URL {
    appRoot(from: file).appendingPathComponent("V2", isDirectory: true)
  }

  static func repoRoot(from file: String = #filePath) -> URL {
    appRoot(from: file).deletingLastPathComponent().deletingLastPathComponent()
  }

  struct Source {
    var name: String
    var path: String
    var text: String
  }

  static func sources(in directory: URL) throws -> [Source] {
    guard FileManager.default.fileExists(atPath: directory.path) else {
      throw NSError(
        domain: "V2SourceTree", code: 1,
        userInfo: [NSLocalizedDescriptionKey: "folder not found: \(directory.path)"])
    }
    let enumerator = FileManager.default.enumerator(
      at: directory, includingPropertiesForKeys: nil)
    var result: [Source] = []
    while let url = enumerator?.nextObject() as? URL {
      guard url.pathExtension == "swift" else { continue }
      result.append(
        Source(
          name: url.lastPathComponent, path: url.path, text: try String(contentsOf: url, encoding: .utf8)))
    }
    return result.sorted { $0.path < $1.path }
  }

  /// The text with every `#if DEBUG ... #endif` block removed.
  static func releaseText(_ text: String) -> String {
    var depth = 0
    var inDebug = false
    var kept: [Substring] = []
    for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      if trimmed.hasPrefix("#if") {
        if inDebug || trimmed == "#if DEBUG" {
          inDebug = true
          depth += 1
          continue
        }
      } else if trimmed == "#endif", inDebug {
        depth -= 1
        if depth == 0 { inDebug = false }
        continue
      }
      if !inDebug { kept.append(line) }
    }
    return kept.joined(separator: "\n")
  }
}

final class V2SourceGuardTests: XCTestCase {
  private func v2Sources() throws -> [V2SourceTree.Source] {
    try V2SourceTree.sources(in: V2SourceTree.v2())
  }

  private func files(containing needle: String, in sources: [V2SourceTree.Source]) -> [String] {
    sources.filter { $0.text.contains(needle) }.map(\.name)
  }

  func testStoreKitLivesOnlyInTheReviewAdapter() throws {
    let sources = try v2Sources()
    XCTAssertEqual(files(containing: "import StoreKit", in: sources), ["SystemReviewRequester.swift"])
    XCTAssertEqual(
      files(containing: "requestReview", in: sources), ["SystemReviewRequester.swift"])
    XCTAssertEqual(
      files(containing: "SKStoreReviewController", in: sources).filter {
        $0 != "SystemReviewRequester.swift"
      }, [])
  }

  func testTheReviewKeysLiveOnlyInTheReviewStore() throws {
    let sources = try v2Sources()
    XCTAssertEqual(files(containing: "\"v2.review", in: sources), ["ReviewPromptStore.swift"])
  }

  func testThereIsNoNewNetworkOrTracking() throws {
    let sources = try v2Sources()
    XCTAssertEqual(files(containing: "URLSession", in: sources), [])
    XCTAssertEqual(files(containing: "import AdSupport", in: sources), [])
    XCTAssertEqual(files(containing: "AppTrackingTransparency", in: sources), [])
  }

  func testTheOnlyReleaseSignpostIsTheDeclaredLaunchOne() throws {
    var found: [String] = []
    for source in try v2Sources() {
      let release = V2SourceTree.releaseText(source.text)
      for needle in ["ContinuousClock", "OSSignposter"] where release.contains(needle) {
        found.append("\(source.name):\(needle)")
      }
    }
    XCTAssertEqual(found, ["AppLog.swift:OSSignposter"])
    let appLog = try XCTUnwrap(try v2Sources().first { $0.name == "AppLog.swift" })
    XCTAssertTrue(appLog.text.contains("enum LaunchSignpost"))
    XCTAssertTrue(appLog.text.contains("declared exception"))
  }

  func testTheTimeSignpostExistsOnlyInDebug() throws {
    let appLog = try XCTUnwrap(try v2Sources().first { $0.name == "AppLog.swift" })
    XCTAssertTrue(appLog.text.contains("enum TimeSignpost"))
    XCTAssertFalse(V2SourceTree.releaseText(appLog.text).contains("TimeSignpost"))
    // The calls in the views are debug-only too, and the three intervals are all marked.
    var callers: Set<String> = []
    for source in try v2Sources() {
      XCTAssertFalse(
        V2SourceTree.releaseText(source.text).contains("TimeSignpost"),
        "\(source.name) uses TimeSignpost in release")
      for name in ["abrir", "sortear", "bora"]
      where source.text.contains("TimeSignpost.begin(\"\(name)\")") {
        callers.insert(name)
      }
    }
    XCTAssertEqual(callers, ["abrir", "sortear", "bora"])
  }

  /// The internal measure of the time to "Bora" is in memory, behind `-ui-expose-times`, and
  /// does not exist in release (NFR2.27, NFR2.31).
  func testTheTimeMarksExistOnlyInDebugAndNeverWriteToDisk() throws {
    var users: [String] = []
    for source in try v2Sources() {
      XCTAssertFalse(
        V2SourceTree.releaseText(source.text).contains("TimeMarks"),
        "\(source.name) uses TimeMarks in release")
      XCTAssertFalse(
        V2SourceTree.releaseText(source.text).contains("DebugTimesProbe"),
        "\(source.name) uses DebugTimesProbe in release")
      if source.text.contains("enum TimeMarks") { users.append(source.name) }
    }
    XCTAssertEqual(users, ["AppLog.swift"])
    let appLog = try XCTUnwrap(try v2Sources().first { $0.name == "AppLog.swift" })
    let marks = try XCTUnwrap(appLog.text.components(separatedBy: "enum TimeMarks").last)
    XCTAssertTrue(marks.contains("-ui-expose-times"))
    for forbidden in ["write(to", "FileManager", "UserDefaults", "FileHandle"] {
      XCTAssertFalse(marks.contains(forbidden), "TimeMarks must not touch disk: \(forbidden)")
    }
  }

  func testTheAppHasNoContinuousClock() throws {
    XCTAssertEqual(files(containing: "ContinuousClock", in: try v2Sources()), [])
  }

  /// One radius for the whole v2 (NFR6.1, NFR6.4): a number written next to `cornerRadius:`
  /// is a finding, except in the file that defines the token.
  func testNoLooseCornerRadiusOutsideTheTheme() throws {
    var found: [String] = []
    for source in try v2Sources() where source.name != "Theme.swift" {
      for (index, line) in source.text.split(
        separator: "\n", omittingEmptySubsequences: false
      ).enumerated() {
        let code = line.trimmingCharacters(in: .whitespaces)
        guard !code.hasPrefix("//") else { continue }
        if code.range(of: #"cornerRadius:\s*[0-9]"#, options: .regularExpression) != nil {
          found.append("\(source.name):\(index + 1)")
        }
      }
    }
    XCTAssertEqual(found, [])
  }

  @MainActor
  func testTheRadiusTokenExists() {
    XCTAssertEqual(Theme.radius, 12)
  }

  func testTheSourceFolderIsFound() {
    XCTAssertThrowsError(
      try V2SourceTree.sources(in: V2SourceTree.v2().appendingPathComponent("missing")))
  }
}
