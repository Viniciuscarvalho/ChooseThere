//
//  AccessibilityRules.swift
//  ChooseThere V2
//
//  The decisions behind large text, Reduce Motion and announcements, as pure functions the
//  views only call (BR25.5 to BR25.7).
//

import CoreGraphics
import Foundation

nonisolated enum AccessibilityRules {
  /// Names are never cut at accessibility sizes (F-01 to F-03).
  static func lineLimit(normal: Int, accessibility: Bool) -> Int? {
    accessibility ? nil : normal
  }

  /// The biggest the name of the result may be at accessibility sizes: a ceiling that
  /// lets the name wrap instead of shrinking (F-04). Below the ceiling, and outside those
  /// sizes, the scaled size stands.
  static let heroCeiling: CGFloat = 96

  static func heroSize(scaled: CGFloat, accessibility: Bool) -> CGFloat {
    accessibility ? min(scaled, heroCeiling) : scaled
  }
}

/// Announces a value only when it changes; a value that goes away and comes back counts as
/// new (F-07, F-08).
nonisolated struct AnnouncementGate: Sendable {
  private var last: String?

  mutating func shouldAnnounce(_ value: String?) -> Bool {
    guard let value, !value.isEmpty else {
      last = nil
      return false
    }
    defer { last = value }
    return value != last
  }
}

nonisolated enum ResultAnnouncement {
  static func text(name: String) -> String { "Sorteado: \(name)" }
}
