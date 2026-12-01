//
//  CatalogDecoder.swift
//  ChooseThere V2
//
//  Reads and validates the bundled catalog off the main thread (BR1.1, BR1.2).
//

import Foundation

nonisolated enum CatalogDecoder {
  private struct File: Decodable {
    let restaurants: [Entry]
  }

  private struct Entry: Decodable {
    let id: String
    let name: String
    let category: String?
    let cuisine: String?
    let address: String?
    let city: String?
    let tags: [String]?
    let externalLink: String?
    let lat: Double?
    let lng: Double?
  }

  struct Invalid: Error {
    let reason: String
  }

  /// The whole catalog is accepted or the whole catalog is refused.
  @concurrent
  static func places(from source: @Sendable () throws -> Data) async throws -> [SavedPlace] {
    let file = try JSONDecoder().decode(File.self, from: source())
    var ids = Set<String>()
    return try file.restaurants.map { entry in
      guard !entry.id.isEmpty, ids.insert(entry.id).inserted else {
        throw Invalid(reason: "empty or repeated id")
      }
      guard !entry.name.trimmingCharacters(in: .whitespaces).isEmpty else {
        throw Invalid(reason: "empty name")
      }
      switch (entry.lat, entry.lng) {
      case (nil, nil):
        break
      case let (lat?, lng?) where (-90...90).contains(lat) && (-180...180).contains(lng):
        break
      default:
        throw Invalid(reason: "incomplete or out of range coordinate")
      }
      let tags = entry.tags ?? []
      return SavedPlace(
        id: entry.id,
        name: entry.name,
        cuisine: entry.cuisine.flatMap(Cuisine.init(rawValue:))
          ?? CuisineMapper.resolve(category: entry.category, tags: tags, name: entry.name),
        category: entry.category,
        tags: tags,
        address: entry.address.flatMap { $0.isEmpty ? nil : $0 },
        city: entry.city.flatMap { $0.isEmpty ? nil : $0 } ?? "São Paulo",
        latitude: entry.lat,
        longitude: entry.lng,
        links: [entry.externalLink].compactMap(\.self).filter { !$0.isEmpty })
    }
  }
}
