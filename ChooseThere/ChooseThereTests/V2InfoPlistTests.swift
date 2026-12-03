//
//  V2InfoPlistTests.swift
//  ChooseThereTests
//
//  The built bundle says what the store listing says: name, language, version, transport
//  exceptions (BR25.14, BR25.17, NFR1.36, NFR1.38, NFR9.56).
//

import XCTest

@testable import ChooseThere

final class V2InfoPlistTests: XCTestCase {
  private var info: [String: Any] {
    Bundle(for: AppModel.self).infoDictionary ?? [:]
  }

  /// The build number of the v1 release in the store.
  private let v1Build = 14

  func testTheDisplayNameIsTheProductName() {
    XCTAssertEqual(info["CFBundleDisplayName"] as? String, "Escolhe Aí")
  }

  func testTheDevelopmentRegionIsBrazilianPortuguese() {
    XCTAssertEqual(info["CFBundleDevelopmentRegion"] as? String, "pt-BR")
    XCTAssertTrue((info["CFBundleLocalizations"] as? [String] ?? []).contains("pt-BR"))
  }

  /// Fails until the person sets MARKETING_VERSION 2.0 and CURRENT_PROJECT_VERSION 15 by
  /// hand in the Xcode project (plan step 28).
  func testTheVersionIsTheV2Release() {
    XCTAssertEqual(info["CFBundleShortVersionString"] as? String, "2.0")
    XCTAssertEqual(info["CFBundleVersion"] as? String, "15")
    XCTAssertGreaterThan(Int(info["CFBundleVersion"] as? String ?? "0") ?? 0, v1Build)
  }

  func testTransportSecurityIsNotOpenedWide() throws {
    let ats = try XCTUnwrap(info["NSAppTransportSecurity"] as? [String: Any])
    XCTAssertEqual(ats["NSAllowsArbitraryLoads"] as? Bool, false)
    let domains = try XCTUnwrap(ats["NSExceptionDomains"] as? [String: Any])
    XCTAssertEqual(
      Set(domains.keys), ["ifood.com.br", "tripadvisor.com", "tripadvisor.com.br"])
  }

  func testTheReviewNoteNamesEveryTransportException() throws {
    let note = try V2StoreDocs.metadata()
    let ats = try XCTUnwrap(info["NSAppTransportSecurity"] as? [String: Any])
    let domains = try XCTUnwrap(ats["NSExceptionDomains"] as? [String: Any])
    for domain in domains.keys {
      XCTAssertTrue(note.contains(domain), "review note misses \(domain)")
    }
  }
}

enum V2StoreDocs {
  static func folder(from file: String = #filePath) -> URL {
    V2SourceTree.repoRoot(from: file).appendingPathComponent("docs/store", isDirectory: true)
  }

  static func metadata(from file: String = #filePath) throws -> String {
    try String(
      contentsOf: folder(from: file).appendingPathComponent("escolhe-ai-v2-metadata.pt-BR.md"),
      encoding: .utf8)
  }
}
