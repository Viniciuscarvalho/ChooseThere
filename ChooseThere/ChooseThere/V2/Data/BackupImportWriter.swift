//
//  BackupImportWriter.swift
//  ChooseThere V2
//
//  Applies an import: transaction first, then settings, then images (BR24.7, NFR9.38).
//

import Foundation
import OSLog

/// Removes the photo files of places that left the list.
nonisolated protocol ImageRemoving: Sendable {
  func remove(restaurantIds: [String]) async
}

/// The v1 keeps its photos in the same folder, under its own ids (BR24.1): while its data
/// is there, nothing is deleted, as in `OrphanImageSweeper`'s launch guard.
nonisolated struct LiveImageRemover: ImageRemoving {
  let keepsV1Images: @Sendable () -> Bool
  let delete: @Sendable (String) async -> Void

  init(
    keepsV1Images: @escaping @Sendable () -> Bool,
    delete: @escaping @Sendable (String) async -> Void = { filename in
      await RestaurantImageStore.shared.delete(filename: filename)
    }
  ) {
    self.keepsV1Images = keepsV1Images
    self.delete = delete
  }

  func remove(restaurantIds: [String]) async {
    guard !keepsV1Images() else { return }
    for id in restaurantIds {
      await delete(RestaurantImageStore.filename(forRestaurantId: id))
    }
  }
}

@MainActor
protocol BackupImportExecuting {
  func execute(plan: ImportPlan, mode: ImportMode) async -> ImportOutcome
}

@MainActor
final class BackupImportWriter: BackupImportExecuting {
  private let writer: ImportStoreWriter
  private let settings: any SettingsStoring
  private let images: any ImageRemoving

  init(writer: ImportStoreWriter, settings: any SettingsStoring, images: any ImageRemoving) {
    self.writer = writer
    self.settings = settings
    self.images = images
  }

  private struct Applied: Sendable {
    var places: Int
    var visits: Int
    var departedPlaceIds: [String]
  }

  func execute(plan: ImportPlan, mode: ImportMode) async -> ImportOutcome {
    let document = plan.document(for: mode)
    let applied: Applied
    do {
      applied = try await writer.run { context in
        let local = LocalSnapshot(
          places: try context.places(), visits: try context.visits(),
          pendingBora: try context.pendingBora())
        let writes =
          mode == .replace
          ? ImportMerger.replace(file: document) : ImportMerger.merge(local: local, file: document)
        if writes.removeAll { try context.removeAll() }
        for place in writes.places { try context.upsert(place: place) }
        for visit in writes.visits { try context.upsert(visit: visit) }
        if case .set(let pending) = writes.pendingBora {
          try context.replacePendingBora(with: pending)
        }
        let kept = Set(writes.places.map(\.id))
        let departed = writes.removeAll ? local.places.map(\.id).filter { !kept.contains($0) } : []
        return Applied(
          places: writes.places.count, visits: writes.visits.count, departedPlaceIds: departed)
      }
    } catch {
      AppLog.data.error("import interrupted")
      return .interrupted
    }

    if mode == .replace, document.settings != nil {
      let result = SettingsApplier.apply(document.settings, to: settings.current)
      settings.update { $0 = result }
    }
    if mode == .replace, !applied.departedPlaceIds.isEmpty {
      await images.remove(restaurantIds: applied.departedPlaceIds)
    }
    AppLog.data.info(
      "import done \(mode == .replace ? "replace" : "merge", privacy: .public) places \(applied.places, privacy: .public) visits \(applied.visits, privacy: .public)"
    )
    return ImportOutcome(
      kind: .done, placesWritten: applied.places, visitsWritten: applied.visits,
      removedPlaceVisits: plan.removedPlaceVisits(for: mode))
  }
}

/// At launch, removes the photo files no place points to any more. Only files older than
/// the launch are touched, so one saved a moment ago is never lost (NFR9.40).
nonisolated enum OrphanImageSweeper {
  static func sweep(directory: URL, knownIds: Set<String>, launchedAt: Date) {
    let known = Set(knownIds.map { RestaurantImageStore.filename(forRestaurantId: $0) })
    guard
      let files = try? FileManager.default.contentsOfDirectory(
        at: directory, includingPropertiesForKeys: [.contentModificationDateKey])
    else { return }
    for file in files where !known.contains(file.lastPathComponent) {
      let modified = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?
        .contentModificationDate
      guard let modified, modified < launchedAt else { continue }
      try? FileManager.default.removeItem(at: file)
    }
  }
}
