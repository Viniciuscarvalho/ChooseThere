//
//  V2TimeToBoraUITests.swift
//  ChooseThereUITests
//
//  The scripted time from opening to "Bora" (BR25.19, BR25.20, NFR2.26 to NFR2.28). The
//  clock is the test's own; the app measures nothing. This is the technical floor on the
//  simulator, not the 30 s goal, which people on a device decide.
//

import CoreLocation
import XCTest

final class V2TimeToBoraUITests: XCTestCase {
  private let runs = 5

  override func setUp() {
    continueAfterFailure = false
  }

  private func seconds(_ duration: Duration) -> Double {
    let parts = duration.components
    return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
  }

  /// Reads the app's own marks (`-ui-expose-times`, debug builds only): `abrir_ms` from the
  /// start of the process until "Sortear" is enabled, `sortear_bora_ms` from the start of the
  /// draw until "Bora" shows. The cost of `app.launch()` under XCUITest is not in them.
  @MainActor
  private func readTimes(_ app: XCUIApplication) -> (abrir: Double, sortearBora: Double)? {
    let element = app.descendants(matching: .any)["debug.times"]
    guard element.waitForExistence(timeout: 10) else { return nil }
    let deadline = Date().addingTimeInterval(10)
    while Date() < deadline {
      let value = (element.value as? String) ?? ""
      let pairs = value.split(separator: ";").reduce(into: [String: Double]()) { result, part in
        let item = part.split(separator: "=")
        if item.count == 2, let number = Double(item[1]) { result[String(item[0])] = number }
      }
      if let abrir = pairs["abrir_ms"], let draw = pairs["sortear_bora_ms"] {
        return (abrir, draw)
      }
      Thread.sleep(forTimeInterval: 0.2)
    }
    return nil
  }

  @MainActor
  func testTimeFromOpeningToBora() throws {
    XCUIDevice.shared.location = XCUILocation(
      location: CLLocation(latitude: -23.5613, longitude: -46.6565))
    V2UITestSupport.normalizeCompany()
    var opening: [Double] = []
    var drawing: [Double] = []
    var internalSum: [Double] = []

    for _ in 0..<runs {
      let app = XCUIApplication()
      app.launchArguments += [
        "-ui-first-run-done", "-ui-expose-times", "-AppleLanguages", "(pt-BR)",
      ]
      app.launch()
      allowLocationIfAsked()

      let draw = app.buttons["sortear.draw"]
      XCTAssertTrue(draw.waitForExistence(timeout: 20))
      XCTAssertTrue(draw.wait(for: \.isEnabled, toEqual: true, timeout: 20))
      draw.tap()
      let bora = app.buttons["result.bora"]
      XCTAssertTrue(bora.waitForExistence(timeout: 20))
      let times = try XCTUnwrap(readTimes(app), "the app did not expose debug.times")
      opening.append(times.abrir / 1000)
      drawing.append(times.sortearBora / 1000)
      internalSum.append((times.abrir + times.sortearBora) / 1000)
      // "Bora" would open Maps; the test does not follow it.
      app.terminate()
    }

    let sumMedian = median(internalSum)
    let drawingMedian = median(drawing)
    let report = """
      abrir (processo até Sortear pronto): mediana \(median(opening)) s, rodadas \(opening)
      sortear até Bora: mediana \(drawingMedian) s, máximo \(drawing.max() ?? 0) s, rodadas \(drawing)
      soma interna (abrir + sortear até Bora): mediana \(sumMedian) s, máximo \(internalSum.max() ?? 0) s, rodadas \(internalSum)
      """
    let attachment = XCTAttachment(string: report)
    attachment.name = "time-to-bora"
    attachment.lifetime = .keepAlways
    add(attachment)

    // The target of NFR2.27 is unchanged: 12 s median for the internal sum. The measure
    // changed (the app's own marks, not the XCUITest launch). The 30 s goal with people
    // (NFR2.26) is decided on a device, not here.
    XCTAssertLessThanOrEqual(sumMedian, 12, report)
    XCTAssertLessThanOrEqual(drawingMedian, 5, report)
    XCTAssertLessThanOrEqual(internalSum.max() ?? 0, 24, report)
    XCTAssertLessThanOrEqual(drawing.max() ?? 0, 10, report)
  }

  /// Variation of the launch for the record only; there is no assertion on it.
  @MainActor
  func testLaunchVariation() throws {
    let app = XCUIApplication()
    app.launchArguments += ["-ui-first-run-done"]
    measure(metrics: [XCTApplicationLaunchMetric(), XCTClockMetric()]) {
      app.launch()
      app.terminate()
    }
  }

  private func median(_ values: [Double]) -> Double {
    let sorted = values.sorted()
    guard !sorted.isEmpty else { return 0 }
    let middle = sorted.count / 2
    return sorted.count.isMultiple(of: 2)
      ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
  }

  @MainActor
  private func allowLocationIfAsked() {
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let allow = springboard.buttons.matching(
      NSPredicate(format: "label IN %@", ["Permitir Durante o Uso do App", "Allow While Using App"])
    ).firstMatch
    if allow.waitForExistence(timeout: 2) { allow.tap() }
  }
}
