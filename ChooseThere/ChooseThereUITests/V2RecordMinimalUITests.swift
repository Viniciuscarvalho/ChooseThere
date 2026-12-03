//
//  V2RecordMinimalUITests.swift
//  ChooseThereUITests
//
//  AC3.1.1 (US3.1): recording a visit with the minimum, the default note and "Salvar",
//  takes less than 10 s, from the tap on "Registrar" until the total of visits changes.
//  Five runs; the median and the maximum are attached. The clock is the test's own. It
//  writes five visits into the simulator's copy of the app.
//

import CoreLocation
import XCTest

final class V2RecordMinimalUITests: XCTestCase {
  private let runs = 5
  private let limit = 10.0

  override func setUp() {
    continueAfterFailure = false
  }

  private func seconds(_ duration: Duration) -> Double {
    let parts = duration.components
    return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
  }

  private func count(_ element: XCUIElement) -> Int? {
    Int(element.label.prefix { $0.isNumber })
  }

  /// Draws a place and taps "Bora" (it opens Maps and leaves a pending visit), then comes back.
  @MainActor
  private func leavePendingBora(_ app: XCUIApplication) {
    app.tabBars.buttons["Sortear"].tap()
    let draw = app.buttons["sortear.draw"]
    XCTAssertTrue(draw.waitForExistence(timeout: 20))
    XCTAssertTrue(draw.wait(for: \.isEnabled, toEqual: true, timeout: 20))
    draw.tap()
    let bora = app.buttons["result.bora"]
    XCTAssertTrue(bora.waitForExistence(timeout: 15))
    bora.tap()
    allowNotificationsIfAsked()
    let maps = XCUIApplication(bundleIdentifier: "com.apple.Maps")
    // Maps only has to be asked: the pending visit is what this test needs, and a cold Maps
    // can be slow on a loaded simulator, so a late Maps is not a failure here.
    _ = maps.wait(for: .runningForeground, timeout: 45)
    app.activate()
    let done = app.buttons["result.done"]
    XCTAssertTrue(done.waitForExistence(timeout: 20))
    done.tap()
  }

  @MainActor
  func testTheMinimalRecordFinishesUnderTenSeconds() throws {
    XCUIDevice.shared.location = XCUILocation(
      location: CLLocation(latitude: -23.5613, longitude: -46.6565))
    V2UITestSupport.normalizeCompany()
    let app = XCUIApplication()
    app.launchArguments += ["-ui-first-run-done", "-AppleLanguages", "(pt-BR)"]
    app.launch()
    allowLocationIfAsked()

    let visitsTab = app.tabBars.buttons["Visitas"]
    XCTAssertTrue(visitsTab.waitForExistence(timeout: 20))
    visitsTab.tap()
    let total = app.descendants(matching: .any)["visits.count"].firstMatch
    XCTAssertTrue(total.waitForExistence(timeout: 10), "no total of visits to compare")

    let clock = ContinuousClock()
    var timings: [Double] = []
    for _ in 0..<runs {
      visitsTab.tap()
      let before = try XCTUnwrap(count(total), total.label)
      leavePendingBora(app)

      // The screen reads the pending Bora when it shows: if it came back before the Bora
      // was stored, leave and come back. Retry only while the button is absent.
      let register = app.buttons["visits.register"]
      var pendingShown = false
      for _ in 0..<3 where !pendingShown {
        visitsTab.tap()
        pendingShown = register.waitForExistence(timeout: 8)
        if !pendingShown { app.tabBars.buttons["Sortear"].tap() }
      }
      if !pendingShown {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "no-pending-bora"
        shot.lifetime = .keepAlways
        add(shot)
      }
      XCTAssertTrue(pendingShown, "no pending Bora to record")
      let save = app.buttons["record.save"]
      let rating = app.descendants(matching: .any)["record.rating"].firstMatch

      let start = clock.now
      // Under load a tap can be lost: tap again only while the form is not there.
      var opened = false
      for _ in 0..<3 where !opened {
        register.tap()
        opened = save.waitForExistence(timeout: 5)
      }
      XCTAssertTrue(opened, "the record form did not open")
      // The minimum: the default note (none typed) and "Salvar"; Salvar needs a rating, so
      // one tap on the stars.
      var rated = false
      for _ in 0..<3 where !rated {
        rating.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)).tap()
        rated = save.isEnabled
      }
      XCTAssertTrue(rated, "the rating did not enable Salvar")
      save.tap()
      let expected = before + 1
      let predicate = NSPredicate { _, _ in self.count(total) == expected }
      let saved = XCTNSPredicateExpectation(predicate: predicate, object: total)
      XCTAssertEqual(XCTWaiter().wait(for: [saved], timeout: 30), .completed, total.label)
      timings.append(seconds(clock.now - start))
    }

    let sorted = timings.sorted()
    let median = sorted[sorted.count / 2]
    let report = """
      registro mínimo (toque em Registrar até o total mudar): mediana \(median) s, \
      máximo \(sorted.last ?? 0) s, rodadas \(timings)
      """
    let attachment = XCTAttachment(string: report)
    attachment.name = "record-minimal"
    attachment.lifetime = .keepAlways
    add(attachment)
    XCTAssertLessThan(median, limit, report)
    XCTAssertLessThan(sorted.last ?? 0, limit * 2, report)
  }

  @MainActor
  private func allowLocationIfAsked() {
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let allow = springboard.buttons.matching(
      NSPredicate(format: "label IN %@", ["Permitir Durante o Uso do App", "Allow While Using App"])
    ).firstMatch
    if allow.waitForExistence(timeout: 5) { allow.tap() }
  }

  /// The first "Bora" asks to send notifications, before Maps opens.
  @MainActor
  private func allowNotificationsIfAsked() {
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let allow = springboard.buttons.matching(
      NSPredicate(format: "label IN %@", ["Permitir", "Allow"])
    ).firstMatch
    if allow.waitForExistence(timeout: 3) { allow.tap() }
  }
}
