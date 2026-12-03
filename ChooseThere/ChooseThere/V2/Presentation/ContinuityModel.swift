//
//  ContinuityModel.swift
//  ChooseThere V2
//
//  The root of what u6 adds: the gear, the Settings, the first opening and the v1 notice
//  (BR24.2 to BR24.4, BR24.13).
//

import Foundation
import Observation

/// The five things the Settings hold, and nothing else.
enum SettingsSection: CaseIterable {
  case learning, repeatLimit, city, lookAround, backup

  var title: String {
    switch self {
    case .learning: "Aprendizado"
    case .repeatLimit: "Limite de repetição"
    case .city: "Cidade"
    case .lookAround: "Look Around"
    case .backup: "Backup"
    }
  }
}

@MainActor
@Observable
final class ContinuityModel {
  let onboarding: OnboardingModel
  private(set) var settings: SettingsModel?
  /// The notice asked to import: the file picker opens as the Settings appear.
  var pickerRequested = false

  @ObservationIgnored private let services: AppServices
  @ObservationIgnored private let backup: BackupServices

  init(services: AppServices, backup: BackupServices) {
    self.services = services
    self.backup = backup
    onboarding = OnboardingModel(
      settings: services.settings, location: services.location, hasV1Data: backup.hasV1Data)
  }

  var showsFirstRun: Bool { onboarding.isShowingFirstRun }
  var showsV1Notice: Bool { onboarding.showsV1Notice }

  func openSettings() {
    guard settings == nil else { return }
    let importer = ImportModel(
      loader: backup.loader, places: services.places, executing: backup.importer)
    settings = SettingsModel(
      settings: services.settings, exporter: backup.exporter, importer: importer)
  }

  func closeSettings() {
    settings = nil
    pickerRequested = false
  }

  func importFromNotice() {
    onboarding.noticeClosed()
    openSettings()
    pickerRequested = true
  }

  func dismissNotice() {
    onboarding.noticeClosed()
  }
}
