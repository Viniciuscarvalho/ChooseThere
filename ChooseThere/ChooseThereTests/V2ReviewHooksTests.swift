//
//  V2ReviewHooksTests.swift
//  ChooseThereTests
//
//  How a saved visit reaches the review coordinator, and which screens cancel it (BR25.1,
//  BR25.4, NFR9.50, NFR9.52). The screens are proved by reading their source.
//

import XCTest

@testable import ChooseThere

@MainActor
final class V2ReviewHooksTests: XCTestCase {
  private func pending() -> PendingBora {
    PendingBora(
      id: "p", restaurantId: "a", restaurantName: "Lugar a", cuisine: .bar,
      createdAt: Date(timeIntervalSince1970: 1_800_000_000))
  }

  private func saved() -> PlaceVisit {
    PlaceVisit(
      id: "old", restaurantId: "a", restaurantName: "Lugar a", cuisine: .bar, date: .now,
      recordedAt: .now, rating: 2)
  }

  // MARK: - RecordModel.onSaved

  func testRegisteringHandsTheVisitThatRegisterReturned() {
    let visits = FakeVisits()
    let model = RecordModel(pending: pending(), visits: visits)
    model.rating = 5
    var received: [PlaceVisit] = []
    var errorSeen: [String?] = []
    model.onSaved = {
      received.append($0)
      errorSeen.append(model.error)
    }

    XCTAssertTrue(model.save())

    XCTAssertEqual(received.map(\.id), visits.recorded.map(\.id))
    XCTAssertEqual(received.first?.rating, 5)
    XCTAssertEqual(errorSeen.count, 1)
    XCTAssertNil(errorSeen[0], "onSaved runs after the error was cleared")
  }

  func testEditingHandsTheEditedVisit() {
    let visits = FakeVisits()
    let model = RecordModel(editing: saved(), visits: visits)
    model.rating = 5
    var received: [PlaceVisit] = []
    model.onSaved = { received.append($0) }

    XCTAssertTrue(model.save())

    XCTAssertEqual(received.map(\.id), ["old"])
    XCTAssertEqual(received.first?.rating, 5)
  }

  func testAFailedWriteDoesNotCallOnSaved() {
    let visits = FakeVisits()
    visits.error = .writeFailed
    let model = RecordModel(pending: pending(), visits: visits)
    model.rating = 5
    var calls = 0
    model.onSaved = { _ in calls += 1 }

    XCTAssertFalse(model.save())
    XCTAssertEqual(calls, 0)
  }

  func testWithoutOnSavedSavingStillWorks() {
    let visits = FakeVisits()
    let model = RecordModel(pending: pending(), visits: visits)
    model.rating = 4
    XCTAssertNil(model.onSaved)
    XCTAssertTrue(model.save())
    XCTAssertEqual(visits.recorded.count, 1)
  }

  // MARK: - Source: where the pending decision is cancelled

  private func presentation(_ name: String) throws -> String {
    let url = V2SourceTree.v2().appendingPathComponent("Presentation/\(name)")
    return try String(contentsOf: url, encoding: .utf8)
  }

  /// The text of the `.onChange(of: <expression>)` closure that starts at `marker`.
  private func closure(after marker: String, in text: String) throws -> String {
    let start = try XCTUnwrap(text.range(of: marker), "\(marker) not found")
    var depth = 0
    var body = ""
    var opened = false
    for character in text[start.upperBound...] {
      if character == "{" {
        depth += 1
        opened = true
      }
      if opened { body.append(character) }
      if character == "}" {
        depth -= 1
        if opened, depth == 0 { break }
      }
    }
    return body
  }

  func testSortearViewCancelsInTheThreeChangeHandlers() throws {
    let text = try presentation("SortearView.swift")
    for marker in [
      ".onChange(of: model.duo?.id)", ".onChange(of: model.round?.id)",
      ".onChange(of: router.destination, initial: true)",
    ] {
      let body = try closure(after: marker, in: text)
      XCTAssertTrue(body.contains("review?.cancelPending()"), "\(marker) must cancel")
    }
  }

  func testWantToGoViewCancelsWhenARoundOpens() throws {
    let text = try presentation("WantToGoView.swift")
    let body = try closure(after: ".onChange(of: model.round?.id)", in: text)
    XCTAssertTrue(body.contains("review?.cancelPending()"))
  }

  func testClosingARoundDoesNotCancel() throws {
    for name in ["SortearView.swift", "WantToGoView.swift"] {
      let text = try presentation(name)
      let body = try closure(after: "func roundClosed()", in: text)
      XCTAssertFalse(body.contains("cancelPending"), "\(name) roundClosed must not cancel")
    }
  }

  func testEveryRecordViewCallPassesOnSaved() throws {
    for name in ["VisitsView.swift", "PlaceDetailView.swift"] {
      let text = try presentation(name)
      let calls = text.components(separatedBy: "RecordView(").count - 1
      let wired = text.components(separatedBy: "onSaved:").count - 1
      XCTAssertEqual(calls, 2, name)
      XCTAssertEqual(wired, 2, "\(name) must pass onSaved to both RecordView calls")
    }
  }
}
