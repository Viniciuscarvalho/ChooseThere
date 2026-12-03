//
//  BoardRules.swift
//  ChooseThere V2
//
//  Which names fit the candidate board, and how the draw animation is timed (BR3.2).
//

import Foundation
import SwiftUI

nonisolated enum BoardLayout {
  static let maximumNames = 8
  static let minimumNames = 3

  /// Whole names only: at least three, at most eight, counting the lines each one takes.
  static func visible<Item>(_ items: [Item], lines: Int, linesFor: (Item) -> Int) -> [Item] {
    var used = 0
    var shown: [Item] = []
    for item in items.prefix(maximumNames) {
      let cost = linesFor(item)
      guard shown.count < minimumNames || used + cost <= lines else { break }
      shown.append(item)
      used += cost
    }
    return shown
  }
}

/// Seconds from the start of the animation.
nonisolated enum DrawAnimation {
  static let lastStrike = 1.2
  static let winner = 1.35
  static let result = 1.7
  /// The result finishes fading in here (NFR2.4: at most 2 s).
  static let end = 1.95

  /// How the result fades in; `nil` with Reduce Motion, so it simply appears (F-09).
  static func curve(reduceMotion: Bool) -> Animation? {
    reduceMotion ? nil : .easeInOut(duration: end - result)
  }

  /// The short curves of a strike and of the winner's highlight.
  static func quick(reduceMotion: Bool, duration: Double) -> Animation? {
    reduceMotion ? nil : .easeOut(duration: duration)
  }

  /// The header of the animation, also its VoiceOver label.
  static func header(total: Int) -> String { "Sorteando entre \(total)" }

  /// Real candidates in board order, the winner always among them.
  static func names<Item: Equatable>(from candidates: [Item], winner: Item) -> [Item] {
    var shown = Array(candidates.prefix(BoardLayout.maximumNames))
    if !shown.contains(winner) {
      shown[shown.count - 1] = winner
    }
    return shown
  }

  /// When each losing name is struck: farther apart each time, the last at `lastStrike`.
  static func strikeTimes(count: Int) -> [Double] {
    guard count > 0 else { return [] }
    return (1...count).map { step in
      let progress = Double(step) / Double(count)
      return lastStrike * progress * progress
    }
  }
}
