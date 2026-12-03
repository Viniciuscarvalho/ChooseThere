//
//  NotificationCentering.swift
//  ChooseThere V2
//
//  A thin boundary over the system's notification center, so tests never touch it.
//  Local notifications only (NFR1.11).
//

import Foundation
import UserNotifications

nonisolated enum NotificationAuthorization: Sendable {
  case undetermined, denied, authorized
}

@MainActor
protocol NotificationCentering {
  func authorization() async -> NotificationAuthorization
  func requestAuthorization() async throws
  func add(_ request: ReminderRequest) async throws
  func removePending(identifier: String)
  func removeDelivered(identifier: String)
}

struct SystemNotificationCenter: NotificationCentering {
  private var center: UNUserNotificationCenter { .current() }

  func authorization() async -> NotificationAuthorization {
    await withCheckedContinuation { continuation in
      center.getNotificationSettings { settings in
        switch settings.authorizationStatus {
        case .notDetermined: continuation.resume(returning: .undetermined)
        case .denied: continuation.resume(returning: .denied)
        default: continuation.resume(returning: .authorized)
        }
      }
    }
  }

  func requestAuthorization() async throws {
    _ = try await center.requestAuthorization(options: [.alert, .sound])
  }

  func add(_ request: ReminderRequest) async throws {
    let content = UNMutableNotificationContent()
    content.title = request.title
    content.body = request.body
    content.sound = .default
    content.userInfo = [ReminderRules.pendingKey: request.pendingId]
    // The system rejects an interval of zero or less.
    let trigger = UNTimeIntervalNotificationTrigger(
      timeInterval: max(1, request.fireAt.timeIntervalSinceNow), repeats: false)
    try await center.add(
      UNNotificationRequest(identifier: request.identifier, content: content, trigger: trigger))
  }

  func removePending(identifier: String) {
    center.removePendingNotificationRequests(withIdentifiers: [identifier])
  }

  func removeDelivered(identifier: String) {
    center.removeDeliveredNotifications(withIdentifiers: [identifier])
  }
}
