//
//  RestaurantRepository.swift
//  ChooseThere
//
//  Created by Vinicius Carvalho Marques on 12/18/25.
//

import Foundation

/// Errors from the CRUD surface of `RestaurantRepository` (`create`/`update`/`delete`/
/// `archive`/`updateImage`). The older narrow update methods (favorite, Apple Maps
/// enrichment, rating snapshot) intentionally keep their existing silent-no-op-on-missing
/// behavior and do not throw these.
enum RestaurantRepositoryError: Error, LocalizedError, Equatable {
  case notFound(String)
  case duplicateID(String)

  var errorDescription: String? {
    switch self {
    case .notFound(let id):
      return "Restaurante não encontrado: \(id)"
    case .duplicateID(let id):
      return "Já existe um restaurante com este ID: \(id)"
    }
  }
}

/// Contract for restaurant data access (Domain layer)
protocol RestaurantRepository {
  /// Fetch all restaurants
  func fetchAll() throws -> [Restaurant]
  /// Fetch a single restaurant by its stable id
  func fetch(id: String) throws -> Restaurant?
  /// Set the favorite status for a restaurant
  func setFavorite(id: String, isFavorite: Bool) throws
  
  // MARK: - Location Enrichment
  
  /// Atualiza os dados de localização resolvida via Apple Maps
  func updateApplePlaceData(
    id: String,
    lat: Double,
    lng: Double,
    applePlaceName: String?,
    applePlaceAddress: String?
  ) throws
  
  /// Marca um restaurante como não resolvido pelo Apple Maps
  func markApplePlaceUnresolved(id: String) throws
  
  // MARK: - Rating Snapshot
  
  /// Atualiza o snapshot de rating interno do restaurante
  func updateRatingSnapshot(
    id: String,
    average: Double,
    count: Int,
    lastVisitedAt: Date?
  ) throws
  
  /// Busca restaurantes que ainda não foram resolvidos via Apple Maps
  func fetchUnresolvedLocations() throws -> [Restaurant]
  
  // MARK: - External Links
  
  /// Atualiza os links externos do restaurante (TripAdvisor, iFood, 99, imagem)
  func updateExternalLinks(
    id: String,
    tripAdvisorURL: URL?,
    iFoodURL: URL?,
    ride99URL: URL?,
    imageURL: URL?
  ) throws
  
  /// Atualiza apenas o site externo (externalLink) do restaurante
  func updateExternalLink(id: String, externalLink: URL?) throws

  // MARK: - CRUD

  /// Creates a new restaurant. The caller is responsible for a globally-unique `id` with
  /// the right origin prefix (see `Restaurant.makeUserID()` / `.makeAppleMapsID(from:)`)
  /// so it can never collide with a seed id.
  func create(_ restaurant: Restaurant) throws

  /// Overwrites every field of an existing restaurant (except `id`) with the values from
  /// `restaurant`. This is a full replace, not a partial patch — callers should
  /// `fetch(id:)` first, mutate only what the user edited, then pass the result back here.
  func update(_ restaurant: Restaurant) throws

  /// Removes a restaurant from the visible catalog. Seed-origin restaurants are archived
  /// (see `archive(id:)`) so a future reseed can't resurrect something the user deleted;
  /// user-created and Apple-Maps-saved restaurants are removed for real.
  func delete(id: String) throws

  /// Marks a restaurant as archived (hidden from `fetchAll()`) without deleting its row.
  func archive(id: String) throws

  /// Updates the locally-cached image filename/source for a restaurant. Pass `nil` for
  /// both to clear a previously-set image.
  func updateImage(id: String, localFilename: String?, source: String?) throws
}



