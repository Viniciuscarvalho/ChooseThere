//
//  V2ContrastTests.swift
//  ChooseThereTests
//
//  The color tokens and their contrast, light and dark (BR25.8).
//

import SwiftUI
import XCTest

@testable import ChooseThere

final class V2ContrastTests: XCTestCase {
  private let tolerance = 0.02

  func testKnownRatios() {
    XCTAssertEqual(ContrastRules.ratio(0x000000, 0xFFFFFF), 21, accuracy: tolerance)
    XCTAssertEqual(ContrastRules.ratio(0x777777, 0xFFFFFF), 4.48, accuracy: tolerance)
  }

  func testTheRatioDoesNotDependOnTheOrder() {
    XCTAssertEqual(
      ContrastRules.ratio(0x123456, 0xFEDCBA), ContrastRules.ratio(0xFEDCBA, 0x123456),
      accuracy: 1e-9)
  }

  func testPrimaryTextOnTheBackground() {
    let t = ThemeTokens.self
    XCTAssertEqual(ContrastRules.ratio(t.textPrimary.light, t.background.light), 19.68, accuracy: tolerance)
    XCTAssertEqual(ContrastRules.ratio(t.textPrimary.dark, t.background.dark), 17.9, accuracy: tolerance)
  }

  func testSecondaryTextOnTheBackground() {
    let t = ThemeTokens.self
    XCTAssertEqual(ContrastRules.ratio(t.textSecondary.light, t.background.light), 6.69, accuracy: tolerance)
    XCTAssertEqual(ContrastRules.ratio(t.textSecondary.dark, t.background.dark), 7.8, accuracy: tolerance)
  }

  func testTextOnTheAccent() {
    let t = ThemeTokens.self
    XCTAssertEqual(ContrastRules.ratio(t.onAccent.light, t.accent.light), 5.28, accuracy: tolerance)
    XCTAssertEqual(ContrastRules.ratio(t.onAccent.dark, t.accent.dark), 6.9, accuracy: tolerance)
  }

  func testEveryTextPairReachesAA() {
    let t = ThemeTokens.self
    let pairs: [(HexPair, HexPair)] = [
      (t.textPrimary, t.background), (t.textSecondary, t.background), (t.onAccent, t.accent),
    ]
    for (foreground, background) in pairs {
      XCTAssertGreaterThanOrEqual(ContrastRules.ratio(foreground.light, background.light), 4.5)
      XCTAssertGreaterThanOrEqual(ContrastRules.ratio(foreground.dark, background.dark), 4.5)
    }
  }

  func testTheAccentOnTheBackgroundReachesTheComponentFloor() {
    let t = ThemeTokens.self
    XCTAssertGreaterThanOrEqual(ContrastRules.ratio(t.accent.light, t.background.light), 3.0)
    XCTAssertGreaterThanOrEqual(ContrastRules.ratio(t.accent.dark, t.background.dark), 3.0)
  }

  func testTokensKeepTheHexValuesThemeUsedBefore() {
    let t = ThemeTokens.self
    XCTAssertEqual(t.background, HexPair(light: 0xFFFFFF, dark: 0x0B0B0B))
    XCTAssertEqual(t.textPrimary, HexPair(light: 0x0B0B0B, dark: 0xF4F4F4))
    XCTAssertEqual(t.textSecondary, HexPair(light: 0x5C5C5C, dark: 0xA3A3A3))
    XCTAssertEqual(t.accent, HexPair(light: 0xC93400, dark: 0xFF6A33))
    XCTAssertEqual(t.onAccent, HexPair(light: 0xFFFFFF, dark: 0x0B0B0B))
  }

  @MainActor
  func testThemeResolvesToTheTokens() {
    let light = UITraitCollection(userInterfaceStyle: .light)
    let dark = UITraitCollection(userInterfaceStyle: .dark)
    let pairs: [(Color, HexPair)] = [
      (Theme.background, ThemeTokens.background), (Theme.textPrimary, ThemeTokens.textPrimary),
      (Theme.textSecondary, ThemeTokens.textSecondary), (Theme.accent, ThemeTokens.accent),
      (Theme.onAccent, ThemeTokens.onAccent),
    ]
    for (color, pair) in pairs {
      XCTAssertEqual(rgb(UIColor(color).resolvedColor(with: light)), pair.light)
      XCTAssertEqual(rgb(UIColor(color).resolvedColor(with: dark)), pair.dark)
    }
  }

  func testCallableOffTheMainActor() async {
    let ratio = await Task.detached { ContrastRules.ratio(0x000000, 0xFFFFFF) }.value
    XCTAssertEqual(ratio, 21, accuracy: tolerance)
  }

  private func rgb(_ color: UIColor) -> UInt32 {
    var r: CGFloat = 0
    var g: CGFloat = 0
    var b: CGFloat = 0
    var a: CGFloat = 0
    color.getRed(&r, green: &g, blue: &b, alpha: &a)
    return (UInt32((r * 255).rounded()) << 16) | (UInt32((g * 255).rounded()) << 8)
      | UInt32((b * 255).rounded())
  }
}
