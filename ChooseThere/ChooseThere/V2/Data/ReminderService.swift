//
//  ReminderService.swift
//  ChooseThere V2
//
//  Permission, scheduling and cancelling of the reminder (BR9.1 to BR9.3).
//

import Foundation
import OSLog

@MainActor
final class ReminderService: ReminderScheduling {
  private let center: any NotificationCentering
  /// The reminder that should exist; `nil` once cancelled.
  private var wanted: ReminderRequest?
  /// The latest scheduling, so tests can wait for it. Nothing else waits.
  private(set) var scheduling: Task<Void, Never>?

  init(center: any NotificationCentering = SystemNotificationCenter()) {
    self.center = center
  }

  func requestPermissionIfUndetermined() async {
    guard await center.authorization() == .undetermined else { return }
    do {
      try await center.requestAuthorization()
    } catch {
      // Counts as not granted; "Bora" goes on.
      log("permission", error)
    }
  }

  func schedule(for pending: PendingBora) {
    let request = ReminderRules.request(for: pending)
    // The previous place leaves now, even if adding the new one fails.
    remove()
    wanted = request
    scheduling = Task { await add(request) }
  }

  func cancel() {
    wanted = nil
    remove()
  }

  private func add(_ request: ReminderRequest) async {
    do {
      try await center.add(request)
    } catch {
      log("schedule", error)
      return
    }
    // The center may answer after a cancel or after a newer "Bora". The identifier is
    // shared, so a late answer would bring the old one back or cover the new one.
    guard wanted != request else { return }
    if let wanted {
      await add(wanted)
    } else {
      remove()
    }
  }

  private func remove() {
    center.removePending(identifier: ReminderRules.identifier)
    center.removeDelivered(identifier: ReminderRules.identifier)
  }

  /// Operation and error type only: no place, no id (NFR9.15, NFR1.8).
  private func log(_ operation: StaticString, _ error: any Error) {
    let error = error as NSError
    AppLog.visits.error(
      "reminder \(operation.description, privacy: .public) failed: \(error.domain, privacy: .public) \(error.code, privacy: .public)"
    )
  }
}
