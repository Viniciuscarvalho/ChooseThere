//
//  V2UITestSupport.swift
//  ChooseThereUITests
//
//  The company choice ("Normal" or "A dois") is remembered between runs (BR11.4). A run
//  that ends in "A dois" leaves the next one without a "Sortear" button, so the tests that
//  need it start by putting the choice back to normal.
//

import XCTest

enum V2UITestSupport {
  /// Launches once, sets the company to "Normal" if it was left on "A dois", and closes.
  @MainActor
  static func normalizeCompany() {
    let app = XCUIApplication()
    app.launchArguments += ["-ui-first-run-done", "-AppleLanguages", "(pt-BR)"]
    app.launch()
    let duoStart = app.buttons["sortear.startDuo"]
    let draw = app.buttons["sortear.draw"]
    _ = duoStart.waitForExistence(timeout: 5)
    if duoStart.exists {
      app.buttons["sortear.company"].tap()
      app.buttons["sortear.company.normal"].tap()
      _ = draw.waitForExistence(timeout: 10)
    }
    app.terminate()
  }
}
