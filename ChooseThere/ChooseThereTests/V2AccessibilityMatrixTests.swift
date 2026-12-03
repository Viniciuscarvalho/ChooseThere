//
//  V2AccessibilityMatrixTests.swift
//  ChooseThereTests
//
//  Every screen file of the v2 is in the accessibility matrix, or is named here with the
//  reason it is not (NFR5.18).
//

import XCTest

@testable import ChooseThere

final class V2AccessibilityMatrixTests: XCTestCase {
  /// The screens of the matrix, by the file that holds them.
  private static let matrix: Set<String> = [
    "SortearView", "DrawFlowView", "DrawResultView", "DuoFlowView", "VisitsView", "RecordView",
    "PlacesView", "PlaceDetailView", "PlaceEditorView", "WantToGoView", "AppSettingsView",
    "BackupSection", "ImportSheet", "FirstRunView", "V1NoticeSheet", "RecoveryView",
    "CityPickerView",
  ]

  /// A screen file the matrix leaves out, and why.
  private static let exceptions: [String: String] = [
    "ShareSheet": "wraps the system share sheet; the system owns its accessibility"
  ]

  func testEveryScreenFileIsInTheMatrixOrNamedAsAnException() throws {
    let root = V2SourceTree.v2().appendingPathComponent("Presentation")
    let files = try V2SourceTree.sources(in: V2SourceTree.v2().appendingPathComponent("Presentation"))
    _ = root
    var screens: Set<String> = []
    for source in files {
      let stem = source.name.replacingOccurrences(of: ".swift", with: "")
      if stem.hasSuffix("View") || stem.hasSuffix("Sheet") { screens.insert(stem) }
    }
    let missing = screens.subtracting(Self.matrix).subtracting(Self.exceptions.keys)
    XCTAssertEqual(missing, [], "screen files outside the matrix")
    for name in Self.exceptions.keys {
      XCTAssertTrue(screens.contains(name), "exception \(name) is not a screen file any more")
    }
  }

  func testEveryNamedScreenStillHasItsSourceFile() throws {
    let names = try V2SourceTree.sources(in: V2SourceTree.v2()).flatMap { source in
      [source.name.replacingOccurrences(of: ".swift", with: "")] + declaredTypes(in: source.text)
    }
    for screen in Self.matrix {
      XCTAssertTrue(names.contains(screen), "\(screen) is not in the source any more")
    }
  }

  private func declaredTypes(in text: String) -> [String] {
    text.components(separatedBy: "\n").compactMap { line in
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      for keyword in ["struct ", "enum ", "final class ", "class "] {
        guard let range = trimmed.range(of: keyword) else { continue }
        let rest = trimmed[range.upperBound...]
        return String(rest.prefix { $0.isLetter || $0.isNumber || $0 == "_" })
      }
      return nil
    }
  }
}
