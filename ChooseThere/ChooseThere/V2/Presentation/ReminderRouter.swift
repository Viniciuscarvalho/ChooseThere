//
//  ReminderRouter.swift
//  ChooseThere V2
//
//  Receives the tap on the reminder and keeps where to go until a screen can go there
//  (BR9.4, NFR9.14). Created and made the notification center's delegate at launch, so a
//  tap with the app closed is not lost.
//

import Foundation
import Observation
import UserNotifications

nonisolated struct ReminderDestination: Equatable, Sendable {
  /// The pending "Bora" the tapped reminder was about, if it said so.
  var pendingId: String?
}

@MainActor
@Observable
final class ReminderRouter: NSObject {
  /// Waiting to be taken.
  private(set) var destination: ReminderDestination?
  /// A round on screen is ended first; the screen that owns it clears this.
  var isRoundOpen = false
  /// An open form keeps what was typed: the destination waits for it to close.
  var isFormOpen = false

  var canAct: Bool { destination != nil && !isRoundOpen && !isFormOpen }

  func receive(pendingId: String?) {
    destination = ReminderDestination(pendingId: pendingId)
  }

  /// Consumes the destination, once, when nothing is in the way.
  func take() -> ReminderDestination? {
    guard canAct else { return nil }
    defer { destination = nil }
    return destination
  }
}

extension ReminderRouter: UNUserNotificationCenterDelegate {
  /// With the app open the reminder still shows, as a banner.
  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .list, .sound])
  }

  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let request = response.notification.request
    if request.identifier == ReminderRules.identifier {
      let pendingId = request.content.userInfo[ReminderRules.pendingKey] as? String
      Task { @MainActor in receive(pendingId: pendingId) }
    }
    completionHandler()
  }
}
