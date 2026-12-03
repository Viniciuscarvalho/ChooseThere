//
//  V2StoreScreenshotUITests.swift
//  ChooseThereUITests
//
//  The five screenshots of the store listing, in order (BR25.16). It tests no logic. Run it
//  on the 6.9" simulator in pt-BR, light mode, with the result bundle OUTSIDE the
//  repository:
//
//    xcrun simctl status_bar booted override --time 9:41 --batteryState charged --batteryLevel 100
//    xcrun simctl ui booted appearance light
//    xcodebuild test -project ChooseThere.xcodeproj -scheme ChooseThere \
//      -destination 'platform=iOS Simulator,name=iPhone 16 Pro Max' \
//      -only-testing:ChooseThereUITests/V2StoreScreenshotUITests \
//      -resultBundlePath <folder outside the repository>/shots.xcresult
//    xcrun xcresulttool export attachments --path <that bundle> --output-path <folder outside>
//
//  The attachments are named `NN-tela`. Nothing from the capture goes into the repository.
//

import CoreLocation
import XCTest

final class V2StoreScreenshotUITests: XCTestCase {
  override func setUp() {
    continueAfterFailure = false
  }

  @MainActor
  func testTheFiveStoreScreenshots() throws {
    XCUIDevice.shared.location = XCUILocation(
      location: CLLocation(latitude: -23.5613, longitude: -46.6565))
    V2UITestSupport.normalizeCompany()
    let app = XCUIApplication()
    app.launchArguments += [
      "-ui-first-run-done", "-AppleLanguages", "(pt-BR)", "-AppleLocale", "pt_BR",
    ]
    app.launch()
    allowLocationIfAsked()

    let draw = app.buttons["sortear.draw"]
    XCTAssertTrue(draw.waitForExistence(timeout: 20))
    XCTAssertTrue(draw.wait(for: \.isEnabled, toEqual: true, timeout: 20))
    shot(app, "01-sortear")

    draw.tap()
    // The strike-through reel runs before the result; one frame of it is the second shot.
    Thread.sleep(forTimeInterval: 0.4)
    shot(app, "02-sorteando")

    XCTAssertTrue(app.buttons["result.bora"].waitForExistence(timeout: 20))
    shot(app, "03-resultado")

    // Fourth shot: "Bora" opens Maps, the app comes back, and the visit is registered.
    // This writes one visit into the simulator's copy of the app.
    app.buttons["result.bora"].tap()
    allowNotificationsIfAsked()
    let maps = XCUIApplication(bundleIdentifier: "com.apple.Maps")
    XCTAssertTrue(maps.wait(for: .runningForeground, timeout: 20), "Maps did not open")
    app.activate()
    let done = app.buttons["result.done"]
    XCTAssertTrue(done.waitForExistence(timeout: 20))
    done.tap()
    app.tabBars.buttons["Visitas"].tap()
    let register = app.buttons["visits.register"]
    XCTAssertTrue(register.waitForExistence(timeout: 10))
    register.tap()
    XCTAssertTrue(app.buttons["record.save"].waitForExistence(timeout: 10))
    shot(app, "04-registrar")
    app.buttons["record.close"].tap()
    app.tabBars.buttons["Sortear"].tap()
    XCTAssertTrue(draw.waitForExistence(timeout: 10))
    app.buttons["sortear.company"].tap()
    app.buttons["sortear.company.duo"].tap()
    let start = app.buttons["sortear.startDuo"]
    XCTAssertTrue(start.waitForExistence(timeout: 10))
    XCTAssertTrue(start.wait(for: \.isEnabled, toEqual: true, timeout: 20))
    shot(app, "05-a-dois")
  }

  @MainActor
  private func shot(_ app: XCUIApplication, _ name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  @MainActor
  private func allowNotificationsIfAsked() {
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let allow = springboard.buttons.matching(NSPredicate(format: "label IN %@", ["Permitir", "Allow"]))
      .firstMatch
    if allow.waitForExistence(timeout: 5) { allow.tap() }
  }

  @MainActor
  private func allowLocationIfAsked() {
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let allow = springboard.buttons.matching(
      NSPredicate(format: "label IN %@", ["Permitir Durante o Uso do App", "Allow While Using App"])
    ).firstMatch
    if allow.waitForExistence(timeout: 3) { allow.tap() }
  }
}
