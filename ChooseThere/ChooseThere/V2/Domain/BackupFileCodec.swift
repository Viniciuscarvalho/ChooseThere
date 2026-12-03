//
//  BackupFileCodec.swift
//  ChooseThere V2
//
//  Reads and writes the backup file, and checks it whole before anything is written
//  (BR24.6). Pure and `nonisolated`: it runs off the main actor (NFR2.25).
//

import Foundation

nonisolated enum BackupFileCodec {
  // MARK: Encoding

  static func encode(_ document: BackupDocument) throws -> Data {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .custom { date, encoder in
      var container = encoder.singleValueContainer()
      try container.encode(date.formatted(Self.fractionalStyle))
    }
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    return try encoder.encode(document)
  }

  // MARK: Decoding

  /// Reads the version first, then the file by the format that version names. A file over
  /// the byte limit is refused before it is read at all.
  static func decode(_ data: Data) -> Result<BackupContent, ImportError> {
    guard data.count <= BackupLimits.maxBytes else { return .failure(.tooLarge) }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .custom { decoder in
      let text = try decoder.singleValueContainer().decode(String.self)
      if let date = try? Date(text, strategy: Self.fractionalStyle) { return date }
      if let date = try? Date(text, strategy: Self.plainStyle) { return date }
      throw DecodingError.dataCorruptedError(
        in: try decoder.singleValueContainer(), debugDescription: "date")
    }

    guard let probe = try? decoder.decode(VersionProbe.self, from: data) else {
      return .failure(.invalidFile)
    }
    guard probe.schemaVersion >= 1 else { return .failure(.unsupportedVersion) }
    do {
      if probe.schemaVersion <= 2 {
        return .success(.legacy(try decoder.decode(LegacyBackup.self, from: data)))
      }
      return .success(.current(try decoder.decode(BackupDocument.self, from: data)))
    } catch {
      return .failure(.invalidFile)
    }
  }

  private struct VersionProbe: Decodable {
    let schemaVersion: Int
  }

  private static let fractionalStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
  private static let plainStyle = Date.ISO8601FormatStyle()
}

nonisolated enum BackupValidator {
  /// `nil` when the whole file may go on to the choice of mode.
  static func validate(_ content: BackupContent, byteCount: Int) -> ImportError? {
    guard byteCount <= BackupLimits.maxBytes else { return .tooLarge }
    switch content {
    case .current(let document):
      return check(
        places: document.restaurants.count, visits: document.visits.count,
        hasPending: document.pendingBora != nil)
    case .legacy(let legacy):
      return check(places: legacy.restaurants.count, visits: legacy.visits.count, hasPending: false)
    }
  }

  private static func check(places: Int, visits: Int, hasPending: Bool) -> ImportError? {
    guard places <= BackupLimits.maxPlaces, visits <= BackupLimits.maxVisits else {
      return .tooLarge
    }
    // A file with only settings has nothing to import.
    guard places > 0 || visits > 0 || hasPending else { return .invalidFile }
    return nil
  }
}
