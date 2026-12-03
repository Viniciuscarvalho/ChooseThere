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
  static let nearby = Logger(subsystem: subsystem, category: "nearby")
  /// Saving, removing and marking places, finding their position and image (NFR9.29).
  /// Operation and error type only: never a name, address, phone or position.
  static let places = Logger(subsystem: subsystem, category: "places")
  /// The review request: only the decision's name, never a rating, a name or a date.
  static let review = Logger(subsystem: subsystem, category: "review")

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
///
/// This is the declared exception (NFR2.31, NFR9.59): the one time signpost that stays in
/// release builds. It is from u1 and writes nothing to disk; every other time signpost
/// is compiled in DEBUG only.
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

#if DEBUG
  import SwiftUI

  /// Intervals for the time to "Bora" (BR25.20): "abrir" from the start of the app until
  /// "Sortear" is ready, "sortear" from the tap on "Sortear" until the result shows, and
  /// "bora" from the tap on "Bora" until Maps was asked. Read them in Instruments, under
  /// Points of Interest. Compiled into debug builds only; nothing is written to disk.
  @MainActor
  enum TimeSignpost {
    private static let signposter = OSSignposter(
      subsystem: AppLog.subsystem, category: .pointsOfInterest)
    private static var intervals: [String: OSSignpostIntervalState] = [:]

    static func begin(_ name: StaticString) {
      intervals["\(name)"] = signposter.beginInterval(name)
    }

    static func end(_ name: StaticString) {
      guard let state = intervals.removeValue(forKey: "\(name)") else { return }
      signposter.endInterval(name, state)
    }
  }

  /// The marks behind the internal time to "Bora" (NFR2.27, NFR2.31): held in memory only,
  /// readable only with `-ui-expose-times`, and compiled into debug builds only. Nothing is
  /// written to disk and nothing of this exists in release.
  ///
  /// `abrir_ms`: from the start of the process until "Sortear" is enabled.
  /// `sortear_bora_ms`: from the start of the draw (the tap on "Sortear") until "Bora" shows.
  @MainActor
  enum TimeMarks {
    static let exposed = ProcessInfo.processInfo.arguments.contains("-ui-expose-times")
    private static var appCodeAt: Date?
    private static var drawEnabledAt: Date?
    private static var drawStartedAt: Date?
    private static var boraShownAt: Date?

    /// The earliest mark of the app's own code, the fallback if the process start is unknown.
    static func appCodeStarted() {
      if appCodeAt == nil { appCodeAt = Date() }
    }

    /// "Sortear" became enabled; the first time counts.
    static func drawEnabled() {
      if drawEnabledAt == nil { drawEnabledAt = Date() }
    }

    static func drawStarted() {
      drawStartedAt = Date()
      boraShownAt = nil
    }

    /// The result with "Bora" showed; the first time after a draw counts.
    static func boraShown() {
      if drawStartedAt != nil, boraShownAt == nil { boraShownAt = Date() }
    }

    /// The moment the process was created by the system, from the kernel's process table.
    nonisolated private static func processStart() -> Date? {
      var info = kinfo_proc()
      var size = MemoryLayout<kinfo_proc>.stride
      var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
      guard sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0) == 0 else { return nil }
      let started = info.kp_proc.p_starttime
      return Date(
        timeIntervalSince1970: TimeInterval(started.tv_sec) + TimeInterval(started.tv_usec) / 1e6)
    }

    /// `abrir_ms=<n>;sortear_bora_ms=<n>` with what is known so far; `nil` unless exposed.
    static var value: String? {
      guard exposed else { return nil }
      var parts: [String] = []
      if let enabled = drawEnabledAt, let origin = processStart() ?? appCodeAt {
        parts.append("abrir_ms=\(Int(enabled.timeIntervalSince(origin) * 1000))")
      }
      if let started = drawStartedAt, let shown = boraShownAt {
        parts.append("sortear_bora_ms=\(Int(shown.timeIntervalSince(started) * 1000))")
      }
      return parts.joined(separator: ";")
    }
  }

  /// An invisible accessibility element carrying `TimeMarks.value` for the interface test.
  struct DebugTimesProbe: View {
    @State private var value = ""

    var body: some View {
      if TimeMarks.exposed {
        Color.clear
          .frame(width: 2, height: 2)
          .accessibilityElement()
          .accessibilityIdentifier("debug.times")
          .accessibilityValue(value)
          .task {
            // The marks are taken as the screen shows; read them until both are there.
            for _ in 0..<100 {
              value = TimeMarks.value ?? ""
              if value.contains("sortear_bora_ms") { break }
              try? await Task.sleep(for: .milliseconds(100))
            }
          }
      }
    }
  }
#endif
