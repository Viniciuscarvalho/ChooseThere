//
//  V2WalkthroughUITests.swift
//  ChooseThereUITests
//
//  The first slice end to end on the simulator: choose, draw, result, open Maps and
//  record the visit, with a simulated position in São Paulo; then open the visit to edit
//  and filter the list. It writes one visit into the simulator's copy of the app.
//

import CoreLocation
import XCTest

final class V2WalkthroughUITests: XCTestCase {
  @MainActor
  func testFromDrawingToTheRecordedVisit() throws {
    continueAfterFailure = false
    // An earlier run may have left the remembered company on "A dois".
    V2UITestSupport.normalizeCompany()
    XCUIDevice.shared.location = XCUILocation(
      location: CLLocation(latitude: -23.5613, longitude: -46.6565))
    let app = XCUIApplication()
    app.launchArguments += ["-ui-first-run-done"]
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

    // Another place from the same round; the first one waits under "Os que saíram".
    let redraw = app.buttons["result.redraw"]
    XCTAssertTrue(redraw.isEnabled, "the first result has re-draws left")
    let name = app.staticTexts["result.name"]
    let firstName = name.label
    redraw.tap()
    let changed = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "label != %@", firstName), object: name)
    XCTAssertEqual(XCTWaiter().wait(for: [changed], timeout: 10), .completed)
    XCTAssertTrue(app.descendants(matching: .any)["result.leftOut"].firstMatch.exists)
    attach(app, "2a-sortear-de-novo")
    XCTAssertTrue(app.buttons["result.notToday"].exists)

    bora.tap()
    allowNotificationsIfAsked()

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

    // A tap on a visit opens it filled in; closing without a change asks nothing.
    // Under load a tap can be lost while the list settles: tap again only while nothing opened.
    var opened = false
    for _ in 0..<3 where !opened {
      app.descendants(matching: .any)["visits.row"].firstMatch.tap()
      opened = save.waitForExistence(timeout: 8)
    }
    XCTAssertTrue(opened, "the visit did not open to edit")
    XCTAssertTrue(save.isEnabled, "a saved visit already has its rating")
    attach(app, "8-editar")
    app.buttons["record.close"].tap()
    XCTAssertTrue(save.waitForNonExistence(timeout: 10))

    // The visit just saved has four stars, so "Melhores" still shows a row.
    app.buttons["visits.filter.melhores"].tap()
    XCTAssertTrue(app.descendants(matching: .any)["visits.row"].firstMatch.exists)
    attach(app, "9-melhores")
    app.buttons["visits.filter.todos"].tap()
    XCTAssertEqual(app.state, .runningForeground)
  }

  /// The places slice: add a place by hand, find it on Lugares, mark "Quero ir", draw from
  /// there and remove it, so the simulator's copy ends as it began.
  @MainActor
  func testAddingAPlaceMarkingQueroIrAndDrawingFromThere() throws {
    continueAfterFailure = false
    XCUIDevice.shared.location = XCUILocation(
      location: CLLocation(latitude: -23.5613, longitude: -46.6565))
    let app = XCUIApplication()
    app.launchArguments += ["-ui-first-run-done"]
    app.launch()
    allowLocationIfAsked()

    let places = app.tabBars.buttons["Lugares"]
    XCTAssertTrue(places.waitForExistence(timeout: 20))
    XCTAssertEqual(app.tabBars.buttons.count, 4, "four tabs: Sortear, Lugares, Quero ir, Visitas")
    places.tap()

    let name = "Teste Quatro \(Int(Date().timeIntervalSince1970))"
    let add = app.buttons["places.add"]
    XCTAssertTrue(add.waitForExistence(timeout: 10))
    attach(app, "p1-lugares")
    add.tap()

    let save = app.buttons["editor.save"]
    XCTAssertTrue(save.waitForExistence(timeout: 10))
    XCTAssertFalse(save.isEnabled, "Salvar needs a name")
    attach(app, "p2-editor")
    let field = app.textFields["editor.name"]
    field.tap()
    field.typeText(name)
    XCTAssertTrue(save.isEnabled)
    save.tap()

    // Without a position the person is told before the editor closes.
    let understood = app.alerts.buttons["OK"]
    if understood.waitForExistence(timeout: 15) {
      attach(app, "p3-sem-localizacao")
      understood.tap()
    }
    XCTAssertTrue(save.waitForNonExistence(timeout: 10), "the editor did not close")

    // The list is alphabetical and lazy: narrow it by the search to reach the new place.
    let search = app.searchFields.firstMatch
    XCTAssertTrue(search.waitForExistence(timeout: 10))
    search.tap()
    search.typeText(name)
    let row = app.descendants(matching: .any).matching(identifier: "places.row").matching(
      NSPredicate(format: "label CONTAINS %@", name)
    ).firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 10), "the new place is not on the list")
    attach(app, "p4-lista")
    row.tap()

    let wantToGo = app.buttons["detail.wantToGo"]
    XCTAssertTrue(wantToGo.waitForExistence(timeout: 10))
    attach(app, "p5-detalhe")
    wantToGo.tap()
    XCTAssertTrue(wantToGo.label.contains("marcado"), "Quero ir did not stick")

    app.tabBars.buttons["Quero ir"].tap()
    let queroIrRow = app.descendants(matching: .any).matching(identifier: "wantToGo.row")
      .matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
    XCTAssertTrue(queroIrRow.waitForExistence(timeout: 10))
    attach(app, "p6-quero-ir")

    let draw = app.buttons["wantToGo.draw"]
    XCTAssertTrue(draw.isEnabled)
    draw.tap()
    let result = app.staticTexts["result.name"]
    XCTAssertTrue(result.waitForExistence(timeout: 15))
    XCTAssertTrue(result.label.contains("Teste Quatro"), "drew outside Quero ir")
    attach(app, "p7-sorteio")
    app.buttons["result.back"].tap()

    // Clean up: the place goes, its mark with it, and so does any left by an earlier run
    // that stopped half way.
    app.tabBars.buttons["Lugares"].tap()
    // The tab keeps the place's screen open: remove from there first.
    var removed = 0
    let first = app.buttons["detail.remove"]
    if first.waitForExistence(timeout: 5) {
      first.tap()
      confirmRemoval(in: app)
      removed += 1
      _ = app.buttons["places.add"].waitForExistence(timeout: 10)
    }
    // Then any left by an earlier run: the search keeps the whole name; narrow it.
    let searchAgain = app.searchFields.firstMatch
    XCTAssertTrue(searchAgain.waitForExistence(timeout: 10))
    searchAgain.tap()
    searchAgain.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: name.count))
    searchAgain.typeText("Teste Quatro")
    let leftovers = app.descendants(matching: .any).matching(identifier: "places.row").matching(
      NSPredicate(format: "label CONTAINS %@", "Teste Quatro")
    ).firstMatch
    while removed < 8, leftovers.waitForExistence(timeout: 3) {
      leftovers.tap()
      let remove = app.buttons["detail.remove"]
      XCTAssertTrue(remove.waitForExistence(timeout: 10))
      remove.tap()
      confirmRemoval(in: app)
      removed += 1
      _ = app.buttons["places.add"].waitForExistence(timeout: 10)
    }
    XCTAssertGreaterThanOrEqual(removed, 1, "the place was not removed")
    XCTAssertTrue(row.waitForNonExistence(timeout: 10), "the place was not removed")
  }

  /// The two-person mode: two turns with a handoff, a draw that respects the combination,
  /// and the fixed text with "Recomeçar" when nothing is in common. It leaves the company
  /// and the distance of the simulator's copy as they were.
  @MainActor
  func testTwoPeopleChooseTogetherAndNothingInCommonRestarts() throws {
    continueAfterFailure = false
    XCUIDevice.shared.location = XCUILocation(
      location: CLLocation(latitude: -23.5613, longitude: -46.6565))
    let app = XCUIApplication()
    app.launchArguments += ["-ui-first-run-done"]
    app.launch()
    allowLocationIfAsked()

    let company = app.buttons["sortear.company"]
    XCTAssertTrue(company.waitForExistence(timeout: 20))
    // Whatever the simulator remembered, start from the normal mode.
    company.tap()
    app.buttons["sortear.company.normal"].tap()
    let draw = app.buttons["sortear.draw"]
    XCTAssertTrue(draw.waitForExistence(timeout: 20))
    XCTAssertTrue(draw.wait(for: \.isEnabled, toEqual: true, timeout: 20))
    // No distance limit, so the draw never depends on where the simulator thinks it is.
    app.buttons["sortear.distance"].tap()
    app.buttons["sortear.distance.any"].tap()
    company.tap()
    app.buttons["sortear.company.duo"].tap()
    let start = app.buttons["sortear.startDuo"]
    XCTAssertTrue(start.waitForExistence(timeout: 10))
    XCTAssertTrue(start.wait(for: \.isEnabled, toEqual: true, timeout: 20))
    attach(app, "d1-comecar-a-dois")

    // The first person likes japonesa; the second one too: the draw is a japonesa place.
    start.tap()
    XCTAssertTrue(app.staticTexts["duo.turn.title"].waitForExistence(timeout: 10))
    XCTAssertEqual(app.staticTexts["duo.turn.title"].label, "Primeira pessoa")
    tapCraving("japonesa", in: app)
    XCTAssertEqual(app.buttons["duo.craving.japonesa"].value as? String, "incluída")
    attach(app, "d2-primeira-pessoa")
    app.buttons["duo.done"].tap()

    let handoff = app.staticTexts["duo.handoff.title"]
    XCTAssertTrue(handoff.waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["duo.craving.japonesa"].exists, "no marks at the handoff")
    XCTAssertFalse(app.staticTexts["duo.counter"].exists, "no number at the handoff")
    attach(app, "d3-passe-o-celular")
    app.buttons["duo.handoff.continue"].tap()

    XCTAssertTrue(app.buttons["duo.craving.japonesa"].waitForExistence(timeout: 10))
    XCTAssertEqual(app.staticTexts["duo.turn.title"].label, "Segunda pessoa")
    XCTAssertEqual(
      app.buttons["duo.craving.japonesa"].value as? String, "neutra",
      "the second turn starts neutral")
    tapCraving("japonesa", in: app)
    attach(app, "d4-segunda-pessoa")
    app.buttons["duo.draw"].tap()
    XCTAssertTrue(app.staticTexts["result.name"].waitForExistence(timeout: 20))
    attach(app, "d5-resultado")

    // Closing the result goes back to Sortear, still in the two-person mode.
    app.buttons["result.back"].tap()
    XCTAssertTrue(start.waitForExistence(timeout: 10))

    // Nothing in common: the fixed text, then "Recomeçar" goes through the handoff.
    start.tap()
    XCTAssertTrue(app.buttons["duo.done"].waitForExistence(timeout: 10))
    tapCraving("japonesa", in: app)
    app.buttons["duo.done"].tap()
    app.buttons["duo.handoff.continue"].tap()
    XCTAssertTrue(app.buttons["duo.draw"].waitForExistence(timeout: 10))
    tapCraving("bar", in: app)
    app.buttons["duo.draw"].tap()
    let text = app.staticTexts["duo.noMatch.text"]
    XCTAssertTrue(text.waitForExistence(timeout: 10))
    XCTAssertTrue(text.label.hasPrefix("Vocês não marcaram nenhuma vontade em comum."), text.label)
    attach(app, "d6-sem-vontade-em-comum")
    app.buttons["duo.restart"].tap()
    XCTAssertTrue(app.buttons["duo.handoff.continue"].waitForExistence(timeout: 10))
    XCTAssertEqual(app.buttons["duo.handoff.continue"].label, "Sou a primeira pessoa")
    app.buttons["duo.handoff.continue"].tap()
    XCTAssertTrue(app.buttons["duo.craving.japonesa"].waitForExistence(timeout: 10))
    XCTAssertEqual(app.staticTexts["duo.turn.title"].label, "Primeira pessoa")
    XCTAssertEqual(app.buttons["duo.craving.japonesa"].value as? String, "neutra")

    // Cancelar erases everything and goes back to Sortear.
    app.buttons["duo.cancel"].tap()
    XCTAssertTrue(start.waitForExistence(timeout: 10))
    XCTAssertEqual(app.buttons["sortear.craving.japonesa"].value as? String, "neutra")

    company.tap()
    app.buttons["sortear.company.normal"].tap()
    XCTAssertTrue(draw.waitForExistence(timeout: 10))
    app.buttons["sortear.distance"].tap()
    app.buttons["sortear.distance.km3"].tap()
  }

  /// The gear, the Settings and back; the learning switch persists; the export warning.
  /// The system file picker is not automated: the import is covered by the model and writer tests.
  @MainActor
  func testTheSettingsOpenChangeAndExportWarns() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments += ["-ui-first-run-done"]
    app.launch()
    allowLocationIfAsked()

    let gear = app.buttons["sortear.settings"]
    XCTAssertTrue(gear.waitForExistence(timeout: 20))
    gear.tap()

    let learning = app.switches["settings.learning"]
    XCTAssertTrue(learning.waitForExistence(timeout: 10))
    attach(app, "6-ajustes")
    let before = learning.value as? String
    // The switch value can lag the tap under load: poll it, never read it once.
    func flip(from old: String?) -> Bool {
      // A tap can land while the screen still moves: tap again only while the value is unchanged.
      for _ in 0..<3 {
        learning.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline {
          if (learning.value as? String) != old { return true }
          RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
      }
      return false
    }
    XCTAssertTrue(flip(from: before))

    // Back to Sortear and in again: the choice stayed.
    app.navigationBars.buttons.element(boundBy: 0).tap()
    XCTAssertTrue(gear.waitForExistence(timeout: 10))
    gear.tap()
    XCTAssertTrue(learning.waitForExistence(timeout: 10))
    XCTAssertNotEqual(learning.value as? String, before)
    let changed = learning.value as? String
    XCTAssertTrue(flip(from: changed), "left as it was found")
    XCTAssertEqual(learning.value as? String, before)

    let export = app.buttons["settings.backup.export"]
    export.scrollIfNeeded(in: app)
    export.tap()
    XCTAssertTrue(app.buttons["Continuar"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.buttons["Cancelar"].exists)
    attach(app, "7-aviso-das-fotos")
    app.buttons["Cancelar"].tap()
    XCTAssertTrue(export.waitForExistence(timeout: 10))
    XCTAssertTrue(export.wait(for: \.isEnabled, toEqual: true, timeout: 10))

    // "Continuar" builds the file and opens the system share sheet.
    export.tap()
    XCTAssertTrue(app.buttons["Continuar"].waitForExistence(timeout: 10))
    app.buttons["Continuar"].tap()
    let share = app.otherElements["ActivityListView"]
    XCTAssertTrue(share.waitForExistence(timeout: 20), "the share sheet did not open")
    attach(app, "7b-folha-de-compartilhar")
    let close = app.buttons.matching(
      NSPredicate(format: "label IN {'Close', 'Fechar'}")
    ).firstMatch
    if close.waitForExistence(timeout: 5) { close.tap() } else { app.swipeDown() }
    if !share.waitForNonExistence(timeout: 10) {
      // The sheet is still up: dismiss it by dragging down from its top edge.
      app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
    }
    // The sheet is gone when the button under it can be tapped again.
    XCTAssertTrue(
      export.wait(for: \.isHittable, toEqual: true, timeout: 15),
      "the share sheet did not close: \(share.exists) \(app.buttons.allElementsBoundByIndex.prefix(8).map(\.label))")
    XCTAssertTrue(export.waitForExistence(timeout: 10))
    XCTAssertTrue(
      export.wait(for: \.isEnabled, toEqual: true, timeout: 10), "the export did not finish")
  }

  /// The first opening shows two screens, once; the v1 notice follows and shows once.
  @MainActor
  func testTheFirstOpeningAndTheV1NoticeShowOnce() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments += ["-ui-reset-first-run", "-ui-fake-v1-data"]
    app.launch()

    XCTAssertTrue(app.staticTexts["firstRun.cityTitle"].waitForExistence(timeout: 20))
    attach(app, "8-primeira-abertura-cidade")
    app.buttons["firstRun.continue"].tap()
    XCTAssertTrue(app.staticTexts["firstRun.locationTitle"].waitForExistence(timeout: 10))
    attach(app, "9-primeira-abertura-localizacao")
    app.buttons["firstRun.skip"].tap()

    let dismiss = app.buttons["v1notice.dismiss"]
    XCTAssertTrue(dismiss.waitForExistence(timeout: 10))
    XCTAssertTrue(app.buttons["v1notice.import"].exists)
    attach(app, "10-aviso-da-v1")
    dismiss.tap()
    XCTAssertTrue(app.buttons["sortear.settings"].waitForExistence(timeout: 20))

    // A new launch with the same data: neither shows again.
    app.terminate()
    let again = XCUIApplication()
    again.launchArguments += ["-ui-fake-v1-data"]
    again.launch()
    XCTAssertTrue(again.buttons["sortear.settings"].waitForExistence(timeout: 20))
    XCTAssertFalse(again.buttons["v1notice.dismiss"].exists)
    XCTAssertFalse(again.staticTexts["firstRun.cityTitle"].exists)
  }

  @MainActor
  private func tapCraving(_ name: String, in app: XCUIApplication) {
    let prefix = app.buttons["duo.draw"].exists || app.buttons["duo.done"].exists ? "duo" : "sortear"
    let word = app.buttons["\(prefix).craving.\(name)"]
    if !word.exists, app.buttons["\(prefix).more"].exists { app.buttons["\(prefix).more"].tap() }
    word.tap()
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

  /// The first "Bora" asks to send notifications, before Maps opens; later runs on the
  /// same simulator are not asked again.
  @MainActor
  private func allowNotificationsIfAsked() {
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let allow = springboard.buttons.matching(
      NSPredicate(format: "label IN %@", ["Permitir", "Allow"])
    ).firstMatch
    let asked = allow.waitForExistence(timeout: 5)
    if asked {
      attach(springboard, "2b-permissao")
      allow.tap()
    }
    print("V2Walkthrough: notification permission \(asked ? "asked and allowed" : "not asked")")
  }

  /// The "Remover" of the system dialog, not the one of the place's screen under it.
  @MainActor
  private func confirmRemoval(in app: XCUIApplication) {
    let confirm = app.buttons.matching(
      NSPredicate(format: "label == 'Remover' AND identifier != 'detail.remove'")
    ).firstMatch
    XCTAssertTrue(confirm.waitForExistence(timeout: 5), "the confirmation did not show")
    confirm.tap()
  }

  @MainActor
  private func attach(_ app: XCUIApplication, _ name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}

private extension XCUIElement {
  /// Brings a control that is below the fold into view.
  @MainActor
  func scrollIfNeeded(in app: XCUIApplication) {
    var attempts = 0
    while !isHittable, attempts < 5 {
      app.swipeUp()
      attempts += 1
    }
  }
}
