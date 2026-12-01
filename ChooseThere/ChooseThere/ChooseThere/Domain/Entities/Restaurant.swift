//
//  Restaurant.swift
//  ChooseThere
//
//  Created by Vinicius Carvalho Marques on 12/18/25.
//

import Foundation

struct Restaurant: Identifiable, Equatable, Hashable {
  let id: String
  var name: String
  var category: String
  var address: String
  var city: String
  var state: String
  var tags: [String]
  var notes: String
  var externalLink: URL?
  var lat: Double
  var lng: Double
  var isFavorite: Bool
  
  // MARK: - Apple Maps Location Enrichment
  
  /// Indica se a localização foi resolvida/validada via Apple Maps
  var applePlaceResolved: Bool
  /// Data da última resolução via Apple Maps
  var applePlaceResolvedAt: Date?
  /// Nome normalizado retornado pelo Apple Maps
  var applePlaceName: String?
  /// Endereço normalizado retornado pelo Apple Maps
  var applePlaceAddress: String?
  
  // MARK: - Internal Rating (Snapshot)
  
  /// Média de rating (0–5) baseada nas avaliações do usuário
  var ratingAverage: Double
  /// Quantidade de avaliações feitas pelo usuário
  var ratingCount: Int
  /// Data da última visita avaliada
  var ratingLastVisitedAt: Date?
  
  // MARK: - External Links (Manual/Curated)
  
  /// URL do restaurante no TripAdvisor (página exata)
  var tripAdvisorURL: URL?
  /// URL do restaurante no iFood (loja/cardápio)
  var iFoodURL: URL?
  /// URL do 99 ou link de corrida (opcional; fallback para rota no Maps)
  var ride99URL: URL?
  /// URL de imagem do restaurante (curada manualmente, maior prioridade)
  var imageURL: URL?

  // MARK: - Distance (Nearby Mode)

  /// Distância calculada em quilômetros (usada no modo "Perto de mim")
  var distanceKm: Double?

  // MARK: - Taxonomy, Provenance & Local Imagery

  /// Canonical Portuguese cuisine. Always resolved — either the persisted `cuisineRaw`
  /// from the model, or a live `CuisineMapper` fallback for rows created before that
  /// field existed. Never optional: every restaurant has a cuisine, even if it's `.outros`.
  var cuisine: Cuisine
  /// Where this row originated from. Scopes the seeder's upsert and delete semantics.
  var origin: RestaurantOrigin
  /// `true` for a seed-origin restaurant the user deleted — hidden from `fetchAll()`.
  var isArchived: Bool
  /// Filename of a locally-cached restaurant image (see `RestaurantImageStore`), if any.
  var localImageFilename: String?
  /// Where `localImageFilename` came from (e.g. "lookAround").
  var imageSource: String?
  /// A single suggested dish, shown on the card to convey what the food is like.
  var signatureDish: String?

  // MARK: - Computed Properties
  
  /// Indica se o restaurante tem avaliações
  var hasRatings: Bool {
    ratingCount > 0
  }
  
  /// Indica se o restaurante é considerado "bem avaliado" (média >= 4 com pelo menos 1 avaliação)
  var isHighlyRated: Bool {
    ratingCount > 0 && ratingAverage >= 4.0
  }
  
  /// Indica se o restaurante tem pelo menos um link externo cadastrado
  var hasExternalLinks: Bool {
    tripAdvisorURL != nil || iFoodURL != nil || ride99URL != nil
  }
  
  // MARK: - Initializer with Defaults
  
  init(
    id: String,
    name: String,
    category: String,
    address: String,
    city: String,
    state: String,
    tags: [String],
    notes: String,
    externalLink: URL? = nil,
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
    tripAdvisorURL: URL? = nil,
    iFoodURL: URL? = nil,
    ride99URL: URL? = nil,
    imageURL: URL? = nil,
    distanceKm: Double? = nil,
    cuisine: Cuisine = .outros,
    origin: RestaurantOrigin = .seed,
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
    self.distanceKm = distanceKm
    self.cuisine = cuisine
    self.origin = origin
    self.isArchived = isArchived
    self.localImageFilename = localImageFilename
    self.imageSource = imageSource
    self.signatureDish = signatureDish
  }
}

// MARK: - Mapping

extension Restaurant {
  init(from model: RestaurantModel) {
    self.id = model.id
    self.name = model.name
    self.category = model.category
    self.address = model.address
    self.city = model.city
    self.state = model.state
    self.tags = model.tags
    self.notes = model.notes
    self.externalLink = model.externalLink.flatMap { URL(string: $0) }
    self.lat = model.lat
    self.lng = model.lng
    self.isFavorite = model.isFavorite
    self.applePlaceResolved = model.applePlaceResolved
    self.applePlaceResolvedAt = model.applePlaceResolvedAt
    self.applePlaceName = model.applePlaceName
    self.applePlaceAddress = model.applePlaceAddress
    self.ratingAverage = model.ratingAverage
    self.ratingCount = model.ratingCount
    self.ratingLastVisitedAt = model.ratingLastVisitedAt
    
    // External Links
    self.tripAdvisorURL = model.tripAdvisorURL.flatMap { URL(string: $0) }
    self.iFoodURL = model.iFoodURL.flatMap { URL(string: $0) }
    self.ride99URL = model.ride99URL.flatMap { URL(string: $0) }
    self.imageURL = model.imageURL.flatMap { URL(string: $0) }

    // Taxonomy, Provenance & Local Imagery
    self.cuisine = model.cuisineRaw.flatMap(Cuisine.init(rawValue:))
      ?? CuisineMapper.resolve(category: model.category, tags: model.tags, name: model.name)
    self.origin = RestaurantOrigin(rawValue: model.origin) ?? .seed
    self.isArchived = model.isArchived
    self.localImageFilename = model.localImageFilename
    self.imageSource = model.imageSource
    self.signatureDish = model.signatureDish
  }
}

// MARK: - ID Generation

extension Restaurant {
  /// Generates a globally-unique id for a user-created restaurant. Prefixed so it can
  /// never collide with a seed id — `RestaurantModel.id` is `@Attribute(.unique)`, so a
  /// collision would throw on insert.
  static func makeUserID() -> String {
    "user-\(UUID().uuidString)"
  }

  /// Generates a stable id for a restaurant saved from an Apple Maps ("Perto de mim")
  /// result, reusing `NearbyPlace.id` (itself a stable hash of name + coordinates) so
  /// saving the same place twice always resolves to the same row instead of duplicating it.
  static func makeAppleMapsID(from placeID: String) -> String {
    "am-\(placeID)"
  }
}



