//
//  Theme.swift
//  ChooseThere V2
//
//  The single set of v2 tokens, light and dark (BR6.1). v1's `AppColors` stays untouched.
//

import SwiftUI
import UIKit

enum Theme {
  static let background = color(light: 0xFFFFFF, dark: 0x0B0B0B)
  static let textPrimary = color(light: 0x0B0B0B, dark: 0xF4F4F4)
  static let textSecondary = color(light: 0x5C5C5C, dark: 0xA3A3A3)
  static let accent = color(light: 0xC93400, dark: 0xFF6A33)
  static let onAccent = color(light: 0xFFFFFF, dark: 0x0B0B0B)
  static let separator = Color(.separator)

  enum Space {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 16
    static let l: CGFloat = 24
    static let xl: CGFloat = 40
    /// Screen margin.
    static let margin: CGFloat = 24
  }

  /// Minimum touch target.
  static let target: CGFloat = 44

  static let board = Font.largeTitle.weight(.heavy)
  static let action = Font.title3.bold()
  static let meta = Font.subheadline.weight(.semibold)
  /// About -1% on names.
  static let nameTracking: CGFloat = -0.34

  private static func color(light: UInt32, dark: UInt32) -> Color {
    Color(uiColor: dynamicColor(light: light, dark: dark))
  }

  /// SwiftUI resolves colors on its render thread, so the provider must not belong to the
  /// main actor: it would end the app there.
  nonisolated private static func dynamicColor(light: UInt32, dark: UInt32) -> UIColor {
    UIColor { traits in
      let hex = traits.userInterfaceStyle == .dark ? dark : light
      return UIColor(
        red: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: 1)
    }
  }
}

/// A capsule is only ever an action.
struct CapsuleActionStyle: ButtonStyle {
  var fill = Theme.accent
  var text = Theme.onAccent

  func makeBody(configuration: Configuration) -> some View {
    CapsuleBody(configuration: configuration, fill: fill, text: text)
  }

  private struct CapsuleBody: View {
    let configuration: Configuration
    let fill: Color
    let text: Color
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
      configuration.label
        .font(Theme.action)
        .multilineTextAlignment(.center)
        .foregroundStyle(text)
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
        .frame(maxWidth: .infinity, minHeight: Theme.target)
        .background(fill, in: Capsule())
        .contentShape(Capsule())
        .opacity(isEnabled ? 1 : 0.4)
        .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
        .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
  }
}

/// A secondary action: text only, with a full touch target.
struct TextActionStyle: ButtonStyle {
  var color = Theme.accent

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(Theme.action)
      .foregroundStyle(color)
      .frame(minWidth: Theme.target, minHeight: Theme.target)
      .contentShape(Rectangle())
      .opacity(configuration.isPressed ? 0.6 : 1)
  }
}
