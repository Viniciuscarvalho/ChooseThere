//
//  V1Detection.swift
//  ChooseThere V2
//
//  Tells whether the app still holds data of the v1, without opening or changing it
//  (BR24.5, NFR9.43). Any doubt answers "no".
//

import Foundation
import OSLog

nonisolated protocol V1Probing: Sendable {
  func fileExists(at url: URL) throws -> Bool
  func hasKey(_ key: String) throws -> Bool
}

nonisolated struct SystemV1Probe: V1Probing, @unchecked Sendable {
  let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  func fileExists(at url: URL) throws -> Bool {
    FileManager.default.fileExists(atPath: url.path)
  }

  func hasKey(_ key: String) throws -> Bool {
    defaults.object(forKey: key) != nil
  }
}

nonisolated struct V1Detection: Sendable {
  static let storeFileName = "default.store"
  static let settingsKeys = [
    "hasCityOnboardingCompleted", "selectedCityKey", "learningEnabled", "hasSeenOnboarding",
  ]

  let probe: any V1Probing
  let applicationSupport: URL

  init(
    probe: any V1Probing = SystemV1Probe(),
    applicationSupport: URL = .applicationSupportDirectory
  ) {
    self.probe = probe
    self.applicationSupport = applicationSupport
  }

  func hasV1Data() -> Bool {
    do {
      if try probe.fileExists(at: applicationSupport.appendingPathComponent(Self.storeFileName)) {
        return true
      }
      for key in Self.settingsKeys where try probe.hasKey(key) { return true }
      return false
    } catch {
      AppLog.data.error("v1.detection failed")
      return false
    }
  }
}
