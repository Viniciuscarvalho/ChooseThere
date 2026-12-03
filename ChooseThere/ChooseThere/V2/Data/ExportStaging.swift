//
//  ExportStaging.swift
//  ChooseThere V2
//
//  Where the export file waits to be shared: a temporary folder, protected, out of the
//  device backup, swept at launch (NFR1.28, NFR1.29).
//

import Foundation

nonisolated struct ExportStaging: Sendable {
  static let folderName = "EscolheAiExport"

  let folder: URL

  init(base: URL = FileManager.default.temporaryDirectory) {
    folder = base.appendingPathComponent(Self.folderName, isDirectory: true)
  }

  func makeFile(named name: String, data: Data) throws -> URL {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var url = folder.appendingPathComponent(name)
    try data.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try url.setResourceValues(values)
    do {
      try FileManager.default.setAttributes(
        [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
        ofItemAtPath: url.path)
    } catch {
      // The file already has a protection class from the write above; log and go on.
      AppLog.failure(AppLog.data, "export.protect", .writeFailed, error)
    }
    return url
  }

  func remove(_ url: URL) {
    try? FileManager.default.removeItem(at: url)
  }

  func sweepAll() {
    try? FileManager.default.removeItem(at: folder)
  }
}
