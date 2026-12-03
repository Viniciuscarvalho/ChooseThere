//
//  ThemeTokens.swift
//  ChooseThere V2
//
//  The color values behind `Theme`, as plain numbers, so contrast can be proved by a test
//  (BR25.8).
//

import Foundation

nonisolated struct HexPair: Equatable, Sendable {
  var light: UInt32
  var dark: UInt32
}

nonisolated enum ThemeTokens {
  static let background = HexPair(light: 0xFFFFFF, dark: 0x0B0B0B)
  static let textPrimary = HexPair(light: 0x0B0B0B, dark: 0xF4F4F4)
  static let textSecondary = HexPair(light: 0x5C5C5C, dark: 0xA3A3A3)
  static let accent = HexPair(light: 0xC93400, dark: 0xFF6A33)
  static let onAccent = HexPair(light: 0xFFFFFF, dark: 0x0B0B0B)
}

/// WCAG 2 contrast ratio.
nonisolated enum ContrastRules {
  static func ratio(_ first: UInt32, _ second: UInt32) -> Double {
    let a = luminance(first)
    let b = luminance(second)
    return (max(a, b) + 0.05) / (min(a, b) + 0.05)
  }

  static func luminance(_ hex: UInt32) -> Double {
    func channel(_ shift: UInt32) -> Double {
      let value = Double((hex >> shift) & 0xFF) / 255
      return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
  }
}
