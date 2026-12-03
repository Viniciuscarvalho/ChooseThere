//
//  BackupExporter.swift
//  ChooseThere V2
//
//  Builds the backup file from what is stored (BR24.1, NFR1.33, NFR9.49).
//

import Foundation

nonisolated enum ExportError: Error, Equatable, Sendable {
  case tooLarge, failed

  var message: String {
    switch self {
    case .tooLarge: "Seus dados são grandes demais para um arquivo só. Nada foi exportado."
    case .failed: "Não foi possível criar o arquivo. Seus dados continuam como estavam."
    }
  }

  var symbol: String { "exclamationmark.triangle" }
}

@MainActor
protocol BackupExportProducing {
  /// The file to share. Call `discard` when the sheet closes.
  func export() throws(ExportError) -> URL
  func discard(_ url: URL)
}

@MainActor
final class BackupExporter: BackupExportProducing {
  private let store: any DataStoring
  private let settings: any SettingsStoring
  private let staging: ExportStaging
  private let now: () -> Date
  private let encode: @Sendable (BackupDocument) throws -> Data

  init(
    store: any DataStoring, settings: any SettingsStoring, staging: ExportStaging = ExportStaging(),
    now: @escaping () -> Date = { .now },
    encode: @escaping @Sendable (BackupDocument) throws -> Data = { try BackupFileCodec.encode($0) }
  ) {
    self.store = store
    self.settings = settings
    self.staging = staging
    self.now = now
    self.encode = encode
  }

  func export() throws(ExportError) -> URL {
    let places: [SavedPlace]
    let visits: [PlaceVisit]
    let pending: PendingBora?
    do {
      (places, visits, pending) = try store.read { context in
        (
          try context.places(), try context.visits(includingPhotos: false),
          try context.pendingBora()
        )
      }
    } catch {
      throw .failed
    }
    guard places.count <= BackupLimits.maxPlaces, visits.count <= BackupLimits.maxVisits else {
      throw .tooLarge
    }

    let date = now()
    let document = BackupDocument(
      exportedAt: date, restaurants: places.map(BackupDocument.Place.init),
      visits: visits.map(BackupDocument.Visit.init),
      pendingBora: pending.map(BackupDocument.Pending.init),
      settings: BackupDocument.Settings(settings.current))
    let data: Data
    do {
      data = try encode(document)
    } catch {
      throw .failed
    }
    guard data.count <= BackupLimits.maxBytes else { throw .tooLarge }

    do {
      return try staging.makeFile(named: Self.fileName(for: date), data: data)
    } catch {
      staging.sweepAll()
      throw .failed
    }
  }

  func discard(_ url: URL) {
    staging.remove(url)
  }

  /// The date only: never a place name.
  private static func fileName(for date: Date) -> String {
    "Escolhe-ai-\(date.formatted(.iso8601.year().month().day().dateSeparator(.dash))).json"
  }
}
