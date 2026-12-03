//
//  StoreRecovery.swift
//  ChooseThere V2
//
//  "Apagar dados e recomeçar" (BR1.3). Only the v2 folder is removed.
//

import Foundation

@MainActor
enum StoreRecovery {
  /// Unmarks the catalog, then removes the v2 folder. The caller must have released the
  /// store; reopening it and loading the catalog again complete the recovery.
  /// The pending "Bora" goes with the data, so its reminder is cancelled too (BR9.3).
  static func erase(
    applicationSupport: URL = .applicationSupportDirectory,
    settings: any SettingsStoring,
    reminder: (any ReminderScheduling)? = nil
  ) throws(DataStoreError) {
    settings.update { $0.catalogLoaded = false }
    let folder = applicationSupport.appendingPathComponent(DataStore.folderName, isDirectory: true)
    if FileManager.default.fileExists(atPath: folder.path) {
      do {
        try FileManager.default.removeItem(at: folder)
      } catch {
        AppLog.failure(AppLog.data, "erase", .writeFailed, error)
        throw .writeFailed
      }
    }
    reminder?.cancel()
  }
}
