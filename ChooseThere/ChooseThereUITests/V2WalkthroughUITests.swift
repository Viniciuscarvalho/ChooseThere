//
//  V2WalkthroughUITests.swift
//  ChooseThereUITests
//
//  The first slice end to end on the simulator: choose, draw, result, open Maps and
//  record the visit, with a simulated position in São Paulo. It writes one visit into the
//  simulator's copy of the app.
//

import CoreLocation
import XCTest

final class V2WalkthroughUITests: XCTestCase {
  @MainActor
  func testFromDrawingToTheRecordedVisit() throws {
    continueAfterFailure = false
    XCUIDevice.shared.location = XCUILocation(
      location: CLLocation(latitude: -23.5613, longitude: -46.6565))
    let app = XCUIApplication()
    app.launch()
    allowLocationIfAsked()

    // The simulator keeps visits from earlier runs: count them to prove this run adds one.
    let visitsTab = app.tabBars.buttons["Visitas"]
    XCTAssertTrue(visitsTab.waitForExistence(timeout: 20))
    visitsTab.tap()
    let total = app.descendants(matching: .any)["visits.count"].firstMatch
    XCTAssertTrue(total.waitForExistence(timeout: 10), "no total of visits to compare")
    let before = try XCTUnwrap(Int(total.label.prefix { $0.isNumber }), total.label)
    app.tabBars.buttons["Sortear"].tap()

    let draw = app.buttons["sortear.draw"]
    XCTAssertTrue(draw.waitForExistence(timeout: 20))
    XCTAssertTrue(draw.wait(for: \.isEnabled, toEqual: true, timeout: 20))
    attach(app, "1-sortear")
    draw.tap()

    let bora = app.buttons["result.bora"]
    XCTAssertTrue(bora.waitForExistence(timeout: 10))
    attach(app, "2-resultado")
    bora.tap()

    let maps = XCUIApplication(bundleIdentifier: "com.apple.Maps")
    XCTAssertTrue(maps.wait(for: .runningForeground, timeout: 20), "Maps did not open")
    attach(maps, "3-mapas")
    app.activate()

    let done = app.buttons["result.done"]
    XCTAssertTrue(done.waitForExistence(timeout: 20))
    XCTAssertTrue(app.staticTexts["result.registered"].exists)
    attach(app, "4-bora")
    done.tap()

    visitsTab.tap()
    let register = app.buttons["visits.register"]
    XCTAssertTrue(register.waitForExistence(timeout: 10))
    attach(app, "5-falta-registrar")
    register.tap()

    let save = app.buttons["record.save"]
    XCTAssertTrue(save.waitForExistence(timeout: 10))
    XCTAssertFalse(save.isEnabled, "Salvar needs a rating")
    // The five stars are one adjustable element; tap where the fourth one is drawn.
    app.descendants(matching: .any)["record.rating"].firstMatch
      .coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)).tap()
    XCTAssertTrue(save.isEnabled)
    attach(app, "6-registrar")
    save.tap()

    let expected = before == 0 ? "1 visita" : "\(before + 1) visitas"
    XCTAssertTrue(
      total.wait(for: \.label, toEqual: expected, timeout: 10),
      "expected \(expected), found \(total.label)")
    XCTAssertTrue(app.descendants(matching: .any)["visits.row"].firstMatch.exists)
    XCTAssertFalse(register.exists, "the pending Bora is gone")
    attach(app, "7-visitas")
    XCTAssertEqual(app.state, .runningForeground)
  }

  @MainActor
  private func allowLocationIfAsked() {
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let allow = springboard.buttons.matching(
      NSPredicate(format: "label IN %@", ["Permitir Durante o Uso do App", "Allow While Using App"])
    ).firstMatch
    if allow.waitForExistence(timeout: 5) {
      allow.tap()
    }
  }

  @MainActor
  private func attach(_ app: XCUIApplication, _ name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
