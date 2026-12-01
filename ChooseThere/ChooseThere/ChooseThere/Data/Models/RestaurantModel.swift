//
//  RestaurantModel.swift
//  ChooseThere
//
//  Created by Vinicius Carvalho Marques on 12/18/25.
//

import Foundation
import SwiftData

@Model
final class RestaurantModel {
  @Attribute(.unique)
  var id: String

  var name: String
  var category: String
  var address: String
  var city: String
  var state: String
  var tags: [String]
  var notes: String
  var externalLink: String?
  var lat: Double
  var lng: Double
  var isFavorite: Bool = false
  
  // MARK: - Apple Maps Location Enrichment
  
  /// Indica se a localização foi resolvida/validada via Apple Maps (MKLocalSearch)
  var applePlaceResolved: Bool = false
  /// Data da última resolução via Apple Maps
  var applePlaceResolvedAt: Date? = nil
  /// Nome normalizado retornado pelo Apple Maps
  var applePlaceName: String? = nil
  /// Endereço normalizado retornado pelo Apple Maps
  var applePlaceAddress: String? = nil
  
  // MARK: - Internal Rating (Snapshot from VisitModel)
  
  /// Média de rating (0–5) baseada nas avaliações do usuário
  var ratingAverage: Double = 0.0
  /// Quantidade de avaliações feitas pelo usuário
  var ratingCount: Int = 0
  /// Data da última visita avaliada
  var ratingLastVisitedAt: Date? = nil
  
  // MARK: - External Links (Manual/Curated)
  
  /// URL do restaurante no TripAdvisor (página exata)
  var tripAdvisorURL: String? = nil
  /// URL do restaurante no iFood (loja/cardápio)
  var iFoodURL: String? = nil
  /// URL do 99 ou link de corrida (opcional; fallback para rota no Maps)
  var ride99URL: String? = nil
  /// URL de imagem do restaurante (curada manualmente, maior prioridade)
  var imageURL: String? = nil

  // MARK: - Taxonomy, Provenance & Local Imagery

  /// `Cuisine.rawValue` — persisted resolution of category/tags into the canonical
  /// Portuguese taxonomy. `nil` on rows created before this field existed; backfilled
  /// once by `CuisineBackfillMigration`. Always resolve through `Restaurant.cuisine`
  /// (which falls back to `CuisineMapper` when this is nil) rather than reading raw.
  var cuisineRaw: String? = nil
  /// `RestaurantOrigin.rawValue`. Scopes `RestaurantSeeder`'s upsert (only `"seed"` rows
  /// are touched) and decides delete semantics (archive vs. hard-delete).
  var origin: String = RestaurantOrigin.seed.rawValue
  /// Soft-delete flag for seed-origin restaurants: hidden from `fetchAll()` but not
  /// removed, so a reseed can never resurrect something the user deleted.
  var isArchived: Bool = false
  /// Filename (not full path) of a locally-cached restaurant image under
  /// `RestaurantImageStore`'s directory, e.g. from an Apple Look Around snapshot.
  var localImageFilename: String? = nil
  /// Where `localImageFilename` came from (e.g. "lookAround"). `nil` when there is none.
  var imageSource: String? = nil
  /// A single suggested dish, e.g. "Peça: Moqueca de banana-da-terra" — conveys what the
  /// food is like without needing a photo or a full menu/dish data model.
  var signatureDish: String? = nil

  init(
    id: String,
    name: String,
    category: String,
    address: String,
    city: String,
    state: String,
    tags: [String],
    notes: String,
    externalLink: String?,
    lat: Double,
    lng: Double,
    isFavorite: Bool = false,
    applePlaceResolved: Bool = false,
    applePlaceResolvedAt: Date? = nil,
    applePlaceName: String? = nil,
    applePlaceAddress: String? = nil,
    ratingAverage: Double = 0,
    ratingCount: Int = 0,
    ratingLastVisitedAt: Date? = nil,
    tripAdvisorURL: String? = nil,
    iFoodURL: String? = nil,
    ride99URL: String? = nil,
    imageURL: String? = nil,
    cuisineRaw: String? = nil,
    origin: String = RestaurantOrigin.seed.rawValue,
    isArchived: Bool = false,
    localImageFilename: String? = nil,
    imageSource: String? = nil,
    signatureDish: String? = nil
  ) {
    self.id = id
    self.name = name
    self.category = category
    self.address = address
    self.city = city
    self.state = state
    self.tags = tags
    self.notes = notes
    self.externalLink = externalLink
    self.lat = lat
    self.lng = lng
    self.isFavorite = isFavorite
    self.applePlaceResolved = applePlaceResolved
    self.applePlaceResolvedAt = applePlaceResolvedAt
    self.applePlaceName = applePlaceName
    self.applePlaceAddress = applePlaceAddress
    self.ratingAverage = ratingAverage
    self.ratingCount = ratingCount
    self.ratingLastVisitedAt = ratingLastVisitedAt
    self.tripAdvisorURL = tripAdvisorURL
    self.iFoodURL = iFoodURL
    self.ride99URL = ride99URL
    self.imageURL = imageURL
    self.cuisineRaw = cuisineRaw
    self.origin = origin
    self.isArchived = isArchived
    self.localImageFilename = localImageFilename
    self.imageSource = imageSource
    self.signatureDish = signatureDish
  }
}

// MARK: - Mapping

extension RestaurantModel {
  /// Builds a model from a domain `Restaurant`, the mirror of `Restaurant.init(from:)`.
  /// Used by `create(_:)`/`update(_:)` in `SwiftDataRestaurantRepository`.
  convenience init(from restaurant: Restaurant) {
    self.init(
      id: restaurant.id,
      name: restaurant.name,
      category: restaurant.category,
      address: restaurant.address,
      city: restaurant.city,
      state: restaurant.state,
      tags: restaurant.tags,
      notes: restaurant.notes,
      externalLink: restaurant.externalLink?.absoluteString,
      lat: restaurant.lat,
      lng: restaurant.lng,
      isFavorite: restaurant.isFavorite,
      applePlaceResolved: restaurant.applePlaceResolved,
      applePlaceResolvedAt: restaurant.applePlaceResolvedAt,
      applePlaceName: restaurant.applePlaceName,
      applePlaceAddress: restaurant.applePlaceAddress,
      ratingAverage: restaurant.ratingAverage,
      ratingCount: restaurant.ratingCount,
      ratingLastVisitedAt: restaurant.ratingLastVisitedAt,
      tripAdvisorURL: restaurant.tripAdvisorURL?.absoluteString,
      iFoodURL: restaurant.iFoodURL?.absoluteString,
      ride99URL: restaurant.ride99URL?.absoluteString,
      imageURL: restaurant.imageURL?.absoluteString,
      cuisineRaw: restaurant.cuisine.rawValue,
      origin: restaurant.origin.rawValue,
      isArchived: restaurant.isArchived,
      localImageFilename: restaurant.localImageFilename,
      imageSource: restaurant.imageSource,
      signatureDish: restaurant.signatureDish
    )
  }

  /// Copies every field from `restaurant` onto this model, except `id`. Used by
  /// `update(_:)` — a full overwrite, not a partial patch.
  func apply(from restaurant: Restaurant) {
    name = restaurant.name
    category = restaurant.category
    address = restaurant.address
    city = restaurant.city
    state = restaurant.state
    tags = restaurant.tags
    notes = restaurant.notes
    externalLink = restaurant.externalLink?.absoluteString
    lat = restaurant.lat
    lng = restaurant.lng
    isFavorite = restaurant.isFavorite
    applePlaceResolved = restaurant.applePlaceResolved
    applePlaceResolvedAt = restaurant.applePlaceResolvedAt
    applePlaceName = restaurant.applePlaceName
    applePlaceAddress = restaurant.applePlaceAddress
    ratingAverage = restaurant.ratingAverage
    ratingCount = restaurant.ratingCount
    ratingLastVisitedAt = restaurant.ratingLastVisitedAt
    tripAdvisorURL = restaurant.tripAdvisorURL?.absoluteString
    iFoodURL = restaurant.iFoodURL?.absoluteString
    ride99URL = restaurant.ride99URL?.absoluteString
    imageURL = restaurant.imageURL?.absoluteString
    cuisineRaw = restaurant.cuisine.rawValue
    origin = restaurant.origin.rawValue
    isArchived = restaurant.isArchived
    localImageFilename = restaurant.localImageFilename
    imageSource = restaurant.imageSource
    signatureDish = restaurant.signatureDish
  }
}



