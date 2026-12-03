//
//  BackupFileReader.swift
//  ChooseThere V2
//
//  Reads the file the person chose, once, inside its security scope (NFR1.27, NFR9.42).
//

import Foundation

/// What the reader needs from a chosen file; tests pass a fake.
nonisolated protocol BackupFileSource: Sendable {
  /// Whether access was granted; `stopAccess` is called only after a grant.
  func startAccess() -> Bool
  func stopAccess()
  func byteSize() throws -> Int?
  func readAll() throws -> Data
}

nonisolated struct URLBackupSource: BackupFileSource {
  let url: URL

  func startAccess() -> Bool { url.startAccessingSecurityScopedResource() }
  func stopAccess() { url.stopAccessingSecurityScopedResource() }

  func byteSize() throws -> Int? {
    try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
  }

  func readAll() throws -> Data { try Data(contentsOf: url) }
}

nonisolated enum BackupFileReader {
  /// A file over the limit is refused before a byte is read; the chosen file is never
  /// written to.
  static func read(_ source: some BackupFileSource) throws(ImportError) -> Data {
    let granted = source.startAccess()
    defer { if granted { source.stopAccess() } }

    let size: Int
    do {
      guard let reported = try source.byteSize() else { throw ImportError.invalidFile }
      size = reported
    } catch {
      throw .invalidFile
    }
    guard size <= BackupLimits.maxBytes else { throw .tooLarge }

    let data: Data
    do {
      data = try source.readAll()
    } catch {
      throw .invalidFile
    }
    guard data.count <= size, data.count <= BackupLimits.maxBytes else { throw .tooLarge }
    return data
  }
}
