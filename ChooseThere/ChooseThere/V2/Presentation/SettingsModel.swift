//
//  SettingsModel.swift
//  ChooseThere V2
//
//  The Settings screen: learning, repeat limit, city and backup (BR24.13, BR24.14).
//

import Foundation
import Observation

@MainActor
@Observable
final class SettingsModel {
  enum ExportState: Equatable {
    case idle
    /// The warning about the photos, shown before anything is built.
    case confirmingPhotos
    case ready(URL)
    case failed(String)
  }

  static let repeatLimits = 0...50
  static let photosWarning =
    "O backup leva seus lugares, visitas e ajustes, mas não as fotos. Elas ficam só neste aparelho."

  private(set) var learningEnabled: Bool
  private(set) var repeatLimit: Int
  private(set) var city: String
  private(set) var exportState = ExportState.idle

  let importer: ImportModel

  @ObservationIgnored private let settings: any SettingsStoring
  @ObservationIgnored private let exporter: any BackupExportProducing

  init(settings: any SettingsStoring, exporter: any BackupExportProducing, importer: ImportModel) {
    self.settings = settings
    self.exporter = exporter
    self.importer = importer
    let current = settings.current
    learningEnabled = current.learningEnabled
    repeatLimit = current.repeatLimit
    city = current.city
    importer.onImported = { [weak self] in self?.reload() }
  }

  /// The store does not notify, so the model reads it again after every change that
  /// did not come from here.
  func reload() {
    let current = settings.current
    learningEnabled = current.learningEnabled
    repeatLimit = current.repeatLimit
    city = current.city
  }

  func setLearning(_ value: Bool) {
    settings.update { $0.learningEnabled = value }
    reload()
  }

  func setRepeatLimit(_ value: Int) {
    let limited = min(max(value, Self.repeatLimits.lowerBound), Self.repeatLimits.upperBound)
    settings.update { $0.repeatLimit = limited }
    reload()
  }

  func setCity(_ value: String) {
    settings.update { $0.city = value }
    reload()
  }

  // MARK: Backup

  /// An export or an import in progress: a second tap on either does nothing.
  var isBusy: Bool { exportState != .idle || importer.state != .idle }

  var canStartImport: Bool { !isBusy }

  func requestExport() {
    guard !isBusy else { return }
    exportState = .confirmingPhotos
  }

  func confirmExport() {
    guard exportState == .confirmingPhotos else { return }
    do throws(ExportError) {
      exportState = .ready(try exporter.export())
    } catch {
      exportState = .failed(error.message)
    }
  }

  func cancelExport() {
    guard exportState == .confirmingPhotos else { return }
    exportState = .idle
  }

  /// The share sheet closed, whatever the person did there.
  func finishExport() {
    if case .ready(let url) = exportState { exporter.discard(url) }
    exportState = .idle
  }

  func dismissExportError() {
    if case .failed = exportState { exportState = .idle }
  }
}
