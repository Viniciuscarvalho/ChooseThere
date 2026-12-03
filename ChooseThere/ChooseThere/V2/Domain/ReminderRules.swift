//
//  ReminderRules.swift
//  ChooseThere V2
//
//  The one reminder that follows a "Bora": its content, who schedules it and what its
//  tap opens (BR9.2 to BR9.4).
//

import Foundation

/// What goes to the notification center. Only the place name is in the text, and only
/// the pending id travels with it (NFR1.12).
nonisolated struct ReminderRequest: Equatable, Sendable {
  var identifier: String
  var title: String
  var body: String
  var pendingId: String
  var fireAt: Date
}

nonisolated enum ReminderRules {
  /// There is at most one pending "Bora", so there is at most one reminder.
  static let identifier = "bora.reminder"
  static let delay: TimeInterval = 2 * 3_600
  /// The only key of the notification's `userInfo`.
  static let pendingKey = "pendingId"

  static func request(for pending: PendingBora) -> ReminderRequest {
    ReminderRequest(
      identifier: identifier,
      title: "Como foi no \(pending.restaurantName)?",
      body: "Registre em poucos toques.",
      pendingId: pending.id,
      fireAt: pending.createdAt.addingTimeInterval(delay))
  }

  /// The record the tap opens: only when it carries the id of the pending "Bora" that is
  /// still valid. Anything else opens the visits and creates nothing (NFR1.14).
  static func pendingToOpen(tapped: String?, current: PendingBora?) -> PendingBora? {
    guard let tapped, let current, current.id == tapped else { return nil }
    return current
  }
}

/// A failure of the reminder is logged and never undoes anything (NFR9.12).
@MainActor
protocol ReminderScheduling {
  /// Asks for permission only while the person has not decided; returns once decided.
  func requestPermissionIfUndetermined() async
  /// Replaces the previous reminder. Never waits for the system (NFR2.9).
  func schedule(for pending: PendingBora)
  /// Removes the scheduled reminder and the delivered one.
  func cancel()
}
