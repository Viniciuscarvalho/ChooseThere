//
//  PlacesService.swift
//  ChooseThere V2
//
//  The person's list and its one-time load from the catalog (contract C1).
//

import Foundation
import OSLog

@MainActor
protocol PlacesProviding {
  func all() throws(DataStoreError) -> [SavedPlace]
  func save(_ place: SavedPlace) throws(DataStoreError)
  /// "Salvar" on a result of Apple Maps (BR15.1): adds it with the Apple Maps origin, or
  /// returns the place already on the list. All or nothing.
  func saveResult(_ result: PlaceSnapshot) throws(DataStoreError) -> SavedPlace
  /// Does nothing when the v2 catalog was already loaded.
  func loadCatalogIfNeeded() async throws(DataStoreError)
}

@MainActor
final class PlacesService: PlacesProviding {
  private let store: any DataStoring
  private let settings: any SettingsStoring
  private let catalog: @Sendable () throws -> Data
  private let images: (any ImageRemoving)?
  /// The removal of the picture of the last place removed; awaited only by tests.
  private(set) var imageCleanup: Task<Void, Never>?

  /// - Parameter images: deletes the picture of a place that is removed. The live one never
  ///   touches the folder while the v1 data is there (BR24.1).
  init(
    store: any DataStoring,
    settings: any SettingsStoring,
    catalog: @escaping @Sendable () throws -> Data = PlacesService.bundledCatalog,
    images: (any ImageRemoving)? = nil
  ) {
    self.store = store
    self.settings = settings
    self.catalog = catalog
    self.images = images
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

  func saveResult(_ result: PlaceSnapshot) throws(DataStoreError) -> SavedPlace {
    try saveOrFind(result, wantToGo: false)
  }

  /// One transaction: the check for the same place and the write never part (BR1.4). With
  /// `wantToGo`, the place found or created also gets the mark (BR19.2).
  fileprivate func saveOrFind(_ result: PlaceSnapshot, wantToGo: Bool) throws(DataStoreError)
    -> SavedPlace
  {
    var saved: SavedPlace?
    let city = settings.current.city
    try store.transaction { context in
      let existing = try context.places()
      if var same = existing.first(where: {
        $0.id == result.restaurantId
          || (!$0.archived && PlaceMatching.isSamePlace($0.snapshot, result))
      }) {
        if wantToGo, !same.wantToGo {
          same.wantToGo = true
          try context.upsert(same)
        }
        saved = same
        return
      }
      let place = SavedPlace(
        id: result.restaurantId ?? "maps-\(UUID().uuidString)", name: result.name,
        cuisine: result.cuisine, address: result.address, city: city,
        latitude: result.latitude, longitude: result.longitude, wantToGo: wantToGo,
        origin: .nearby)
      try context.upsert(place)
      saved = place
    }
    guard let saved else { throw .writeFailed }
    return saved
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

// MARK: - Editing (C6)

extension PlacesService: PlacesEditing {
  func remove(id: String) throws(DataStoreError) {
    var existed = false
    do throws(DataStoreError) {
      try store.transaction { existed = try $0.deletePlace(id: id) }
    } catch {
      AppLog.places.error("remove \(String(describing: error), privacy: .public)")
      throw error
    }
    // After the write, and never for a place that was not there.
    guard existed, let images else { return }
    imageCleanup = Task { await images.remove(restaurantIds: [id]) }
  }

  func setWantToGo(id: String, _ value: Bool) throws(DataStoreError) {
    var found = false
    do throws(DataStoreError) {
      try store.transaction { context in
        guard var place = try context.place(id: id) else { return }
        place.wantToGo = value
        try context.upsert(place)
        found = true
      }
    } catch {
      AppLog.places.error("setWantToGo \(String(describing: error), privacy: .public)")
      throw error
    }
    guard found else {
      AppLog.places.error("setWantToGo writeFailed: unknown place")
      throw .writeFailed
    }
  }

  func markWantToGo(_ place: PlaceSnapshot) throws(DataStoreError) -> SavedPlace {
    do throws(DataStoreError) {
      return try saveOrFind(place, wantToGo: true)
    } catch {
      AppLog.places.error("markWantToGo \(String(describing: error), privacy: .public)")
      throw error
    }
  }
}
