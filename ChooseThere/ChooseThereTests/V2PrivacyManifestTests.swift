//
//  V2PrivacyManifestTests.swift
//  ChooseThereTests
//
//  The privacy manifest declares what the app does: no tracking, no collected data, and
//  the two required-reason APIs it uses (NFR1.38, NFR4.9, NFR9.56).
//

import CoreGraphics
import ImageIO
import XCTest

@testable import ChooseThere

final class V2PrivacyManifestTests: XCTestCase {
  private func manifest() throws -> [String: Any] {
    let url = try XCTUnwrap(
      Bundle(for: AppModel.self).url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
    let data = try Data(contentsOf: url)
    return try XCTUnwrap(
      PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
  }

  func testNothingIsTrackedOrCollected() throws {
    let plist = try manifest()
    XCTAssertEqual(plist["NSPrivacyTracking"] as? Bool, false)
    XCTAssertEqual((plist["NSPrivacyTrackingDomains"] as? [Any])?.count, 0)
    XCTAssertEqual((plist["NSPrivacyCollectedDataTypes"] as? [Any])?.count, 0)
  }

  func testExactlyTheTwoRequiredReasonCategoriesAreDeclared() throws {
    let plist = try manifest()
    let apis = try XCTUnwrap(plist["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
    var reasons: [String: [String]] = [:]
    for api in apis {
      let category = try XCTUnwrap(api["NSPrivacyAccessedAPIType"] as? String)
      reasons[category] = api["NSPrivacyAccessedAPITypeReasons"] as? [String]
    }
    XCTAssertEqual(apis.count, 2)
    XCTAssertEqual(reasons["NSPrivacyAccessedAPICategoryUserDefaults"], ["CA92.1"])
    XCTAssertEqual(reasons["NSPrivacyAccessedAPICategoryFileTimestamp"], ["C617.1"])
  }
}

final class V2AppIconTests: XCTestCase {
  private var iconSet: URL {
    V2SourceTree.appRoot().appendingPathComponent("Assets.xcassets/AppIcon.appiconset")
  }

  func testEveryListedFileExists() throws {
    let data = try Data(contentsOf: iconSet.appendingPathComponent("Contents.json"))
    let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let images = try XCTUnwrap(json["images"] as? [[String: Any]])
    var listed = 0
    for image in images {
      guard let name = image["filename"] as? String else { continue }
      listed += 1
      XCTAssertTrue(
        FileManager.default.fileExists(atPath: iconSet.appendingPathComponent(name).path),
        "missing \(name)")
    }
    XCTAssertGreaterThan(listed, 0)
  }

  func testTheStoreIconIs1024WithoutAlpha() throws {
    let url = iconSet.appendingPathComponent("icon-ios-1024x1024.png")
    let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
    let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
    XCTAssertEqual(image.width, 1024)
    XCTAssertEqual(image.height, 1024)
    let allowed: [CGImageAlphaInfo] = [.none, .noneSkipLast, .noneSkipFirst]
    XCTAssertTrue(allowed.contains(image.alphaInfo), "alpha: \(image.alphaInfo.rawValue)")
  }
}
