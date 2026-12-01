//
//  PlacesService.swift
//  ChooseThere V2
//
//  The person's list and its one-time load from the catalog (contract C1).
//

import Foundation

@MainActor
protocol PlacesProviding {
  func all() throws(DataStoreError) -> [SavedPlace]
  func save(_ place: SavedPlace) throws(DataStoreError)
  /// Does nothing when the v2 catalog was already loaded.
  func loadCatalogIfNeeded() async throws(DataStoreError)
}

@MainActor
final class PlacesService: PlacesProviding {
  private let store: any DataStoring
  private let settings: any SettingsStoring
  private let catalog: @Sendable () throws -> Data

  init(
    store: any DataStoring,
    settings: any SettingsStoring,
    catalog: @escaping @Sendable () throws -> Data = PlacesService.bundledCatalog
  ) {
    self.store = store
    self.settings = settings
    self.catalog = catalog
  }

  nonisolated static let bundledCatalog: @Sendable () throws -> Data = {
    guard let url = Bundle.main.url(forResource: "Restaurants", withExtension: "json") else {
      throw CocoaError(.fileNoSuchFile)
    }
    return try Data(contentsOf: url)
  }

  func all() throws(DataStoreError) -> [SavedPlace] {
    try store.read { try $0.places() }
  }

  func save(_ place: SavedPlace) throws(DataStoreError) {
    try store.transaction { try $0.upsert(place) }
  }

  func loadCatalogIfNeeded() async throws(DataStoreError) {
    guard !settings.current.catalogLoaded else { return }
    let places: [SavedPlace]
    do {
      places = try await CatalogDecoder.places(from: catalog)
    } catch {
      AppLog.failure(AppLog.catalog, "load catalog", .readFailed, error)
      throw .readFailed
    }
    // Upsert by id in one transaction; the marker is set only after it is written.
    try store.transaction { context in
      for place in places { try context.upsert(place) }
    }
    settings.update { $0.catalogLoaded = true }
  }
}
