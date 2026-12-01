//
//  AppLog.swift
//  ChooseThere V2
//
//  One log subsystem, one category per area (NFR1.10). Names, addresses, coordinates and
//  comments are never logged as public (NFR1.8). Nothing leaves the device.
//

import Foundation
import OSLog

nonisolated enum AppLog {
  static let subsystem = "dev.com.ChooseThere"

  static let data = Logger(subsystem: subsystem, category: "data")
  static let catalog = Logger(subsystem: subsystem, category: "catalog")
  static let draw = Logger(subsystem: subsystem, category: "draw")
  static let location = Logger(subsystem: subsystem, category: "location")
  static let visits = Logger(subsystem: subsystem, category: "visits")

  /// Every failure to open, read or write data: operation, type and the system's error
  /// code, never the data itself (NFR9.8).
  static func failure(
    _ logger: Logger, _ operation: StaticString, _ kind: DataStoreError, _ error: any Error
  ) {
    let error = error as NSError
    logger.error(
      "\(operation.description, privacy: .public) \(String(describing: kind), privacy: .public) \(error.domain, privacy: .public) \(error.code, privacy: .public)"
    )
  }
}

/// The `launchToReady` interval, from the start of the app's code until "Sortear" is
/// ready (NFR2.6). Read it in Instruments.
@MainActor
enum LaunchSignpost {
  private static let signposter = OSSignposter(
    subsystem: AppLog.subsystem, category: .pointsOfInterest)
  private static var interval: OSSignpostIntervalState?

  static func begin() {
    interval = signposter.beginInterval("launchToReady")
  }

  /// Ends the interval once; later calls do nothing.
  static func end() {
    guard let state = interval else { return }
    interval = nil
    signposter.endInterval("launchToReady", state)
  }
}
