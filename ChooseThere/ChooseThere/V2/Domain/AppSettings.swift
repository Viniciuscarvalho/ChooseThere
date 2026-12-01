//
//  AppSettings.swift
//  ChooseThere V2
//
//  The person's preferences (contract C1) and their defaults (BR2.1).
//

import Foundation

nonisolated enum PlaceSource: String, Sendable {
  case myList, nearby
}

nonisolated enum DistanceLimit: String, Sendable {
  case km1, km3, km10, any

  /// `nil` means no limit.
  var meters: Double? {
    switch self {
    case .km1: 1_000
    case .km3: 3_000
    case .km10: 10_000
    case .any: nil
    }
  }
}

nonisolated enum CompanyMode: String, Sendable {
  case normal, duo
}

nonisolated struct AppSettings: Equatable, Sendable {
  var city = "São Paulo"
  var lastSource = PlaceSource.myList
  var lastDistance = DistanceLimit.km3
  var lastCompany = CompanyMode.normal
  var learningEnabled = true
  /// 0 to 50.
  var repeatLimit = 10
  var onboardingDone = false
  var v1NoticeSeen = false
  /// Local marker of the v2 catalog load; not part of the backup.
  var catalogLoaded = false
}

/// Contract C1.
@MainActor
protocol SettingsStoring {
  var current: AppSettings { get }
  func update(_ change: (inout AppSettings) -> Void)
}
