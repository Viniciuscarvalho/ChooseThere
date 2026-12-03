//
//  Backup.swift
//  ChooseThere V2
//
//  The backup file (contract C7): the schema 3 document, the v1 file it also reads, the
//  limits both ways share and the typed results of an import. Pure values, frozen names
//  (BR24.12).
//

import Foundation

// MARK: - Limits

/// One set of limits, read by the importer and the exporter alike (NFR1.33, NFR9.49).
nonisolated enum BackupLimits {
  static let maxBytes = 32 * 1024 * 1024
  static let maxPlaces = 2_000
  static let maxVisits = 40_000
}

// MARK: - Schema 3

/// The file the v2 writes. Names, types and optionality are frozen: new fields in later
/// versions are optional, and unknown ones are ignored on reading.
nonisolated struct BackupDocument: Codable, Equatable, Sendable {
  var schemaVersion = 3
  var exportedAt: Date
  var restaurants: [Place]
  var visits: [Visit]
  var pendingBora: Pending?
  var settings: Settings?

  init(
    exportedAt: Date, restaurants: [Place], visits: [Visit], pendingBora: Pending?,
    settings: Settings?
  ) {
    self.exportedAt = exportedAt
    self.restaurants = restaurants
    self.visits = visits
    self.pendingBora = pendingBora
    self.settings = settings
  }

  private enum CodingKeys: String, CodingKey {
    case schemaVersion, exportedAt, restaurants, visits, pendingBora, settings
  }

  init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    schemaVersion = try values.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 3
    exportedAt = try values.decodeIfPresent(Date.self, forKey: .exportedAt) ?? .distantPast
    restaurants = try values.decodeIfPresent([Place].self, forKey: .restaurants) ?? []
    visits = try values.decodeIfPresent([Visit].self, forKey: .visits) ?? []
    pendingBora = try values.decodeIfPresent(Pending.self, forKey: .pendingBora)
    settings = try values.decodeIfPresent(Settings.self, forKey: .settings)
  }

  func encode(to encoder: any Encoder) throws {
    var values = encoder.container(keyedBy: CodingKeys.self)
    try values.encode(schemaVersion, forKey: .schemaVersion)
    try values.encode(exportedAt, forKey: .exportedAt)
    try values.encode(restaurants, forKey: .restaurants)
    try values.encode(visits, forKey: .visits)
    try values.encodeIfPresent(pendingBora, forKey: .pendingBora)
    try values.encodeIfPresent(settings, forKey: .settings)
  }

  // MARK: Place

  nonisolated struct Place: Codable, Equatable, Sendable {
    var id: String
    var name: String
    var cuisine: String
    var category: String?
    var tags: [String]
    var address: String?
    var neighborhood: String?
    var city: String
    var latitude: Double?
    var longitude: Double?
    var links: [String]
    var phone: String?
    var instagram: String?
    var wantToGo: Bool
    var origin: String
    var archived: Bool

    init(_ place: SavedPlace) {
      id = place.id
      name = place.name
      cuisine = place.cuisine.rawValue
      category = place.category
      tags = place.tags
      address = place.address
      neighborhood = place.neighborhood
      city = place.city
      latitude = place.latitude
      longitude = place.longitude
      links = place.links
      phone = place.phone
      instagram = place.instagram
      wantToGo = place.wantToGo
      origin = place.origin.rawValue
      archived = place.archived
    }

    private enum CodingKeys: String, CodingKey {
      case id, name, cuisine, category, tags, address, neighborhood, city, latitude, longitude
      case links, phone, instagram, wantToGo, origin, archived
    }

    init(from decoder: any Decoder) throws {
      let values = try decoder.container(keyedBy: CodingKeys.self)
      id = try values.decode(String.self, forKey: .id)
      name = try values.decode(String.self, forKey: .name)
      cuisine = try values.decodeIfPresent(String.self, forKey: .cuisine) ?? Cuisine.outros.rawValue
      category = try values.decodeIfPresent(String.self, forKey: .category)
      tags = try values.decodeIfPresent([String].self, forKey: .tags) ?? []
      address = try values.decodeIfPresent(String.self, forKey: .address)
      neighborhood = try values.decodeIfPresent(String.self, forKey: .neighborhood)
      city = try values.decodeIfPresent(String.self, forKey: .city) ?? CityList.defaultCity
      latitude = try values.decodeIfPresent(Double.self, forKey: .latitude)
      longitude = try values.decodeIfPresent(Double.self, forKey: .longitude)
      links = try values.decodeIfPresent([String].self, forKey: .links) ?? []
      phone = try values.decodeIfPresent(String.self, forKey: .phone)
      instagram = try values.decodeIfPresent(String.self, forKey: .instagram)
      wantToGo = try values.decodeIfPresent(Bool.self, forKey: .wantToGo) ?? false
      origin = try values.decodeIfPresent(String.self, forKey: .origin) ?? PlaceOrigin.catalog.rawValue
      archived = try values.decodeIfPresent(Bool.self, forKey: .archived) ?? false
    }

    /// An unknown enumeration value reads as the default, like the store does.
    var saved: SavedPlace {
      SavedPlace(
        id: id, name: name, cuisine: Cuisine(rawValue: cuisine) ?? .outros, category: category,
        tags: tags, address: address, neighborhood: neighborhood, city: city, latitude: latitude,
        longitude: longitude, links: links, phone: phone, instagram: instagram, wantToGo: wantToGo,
        origin: PlaceOrigin(rawValue: origin) ?? .catalog, archived: archived)
    }
  }

  // MARK: Visit

  /// A visit without its photo: the file never carries one (BR24.5).
  nonisolated struct Visit: Codable, Equatable, Sendable {
    var id: String
    var restaurantId: String
    var restaurantName: String
    var latitude: Double?
    var longitude: Double?
    var cuisine: String
    var tagsOfPlace: [String]
    var date: Date
    var recordedAt: Date
    var rating: Int
    var wouldReturn: String?
    var matched: Bool?
    var tags: [String]
    var comment: String?

    init(_ visit: PlaceVisit) {
      id = visit.id
      restaurantId = visit.restaurantId
      restaurantName = visit.restaurantName
      latitude = visit.latitude
      longitude = visit.longitude
      cuisine = visit.cuisine.rawValue
      tagsOfPlace = visit.tagsOfPlace
      date = visit.date
      recordedAt = visit.recordedAt
      rating = visit.rating
      wouldReturn = visit.wouldReturn?.rawValue
      matched = visit.matched
      tags = visit.tags.map(\.rawValue).sorted()
      comment = visit.comment
    }

    private enum CodingKeys: String, CodingKey {
      case id, restaurantId, restaurantName, latitude, longitude, cuisine, tagsOfPlace, date
      case recordedAt, rating, wouldReturn, matched, tags, comment
    }

    init(from decoder: any Decoder) throws {
      let values = try decoder.container(keyedBy: CodingKeys.self)
      id = try values.decode(String.self, forKey: .id)
      restaurantId = try values.decode(String.self, forKey: .restaurantId)
      restaurantName =
        try values.decodeIfPresent(String.self, forKey: .restaurantName) ?? LegacyConverter.removedPlaceName
      latitude = try values.decodeIfPresent(Double.self, forKey: .latitude)
      longitude = try values.decodeIfPresent(Double.self, forKey: .longitude)
      cuisine = try values.decodeIfPresent(String.self, forKey: .cuisine) ?? Cuisine.outros.rawValue
      tagsOfPlace = try values.decodeIfPresent([String].self, forKey: .tagsOfPlace) ?? []
      date = try values.decode(Date.self, forKey: .date)
      recordedAt = try values.decodeIfPresent(Date.self, forKey: .recordedAt) ?? date
      rating = try values.decodeIfPresent(Int.self, forKey: .rating) ?? 0
      wouldReturn = try values.decodeIfPresent(String.self, forKey: .wouldReturn)
      matched = try values.decodeIfPresent(Bool.self, forKey: .matched)
      tags = try values.decodeIfPresent([String].self, forKey: .tags) ?? []
      comment = try values.decodeIfPresent(String.self, forKey: .comment)
    }

    var value: PlaceVisit {
      PlaceVisit(
        id: id, restaurantId: restaurantId, restaurantName: restaurantName, latitude: latitude,
        longitude: longitude, cuisine: Cuisine(rawValue: cuisine) ?? .outros,
        tagsOfPlace: tagsOfPlace, date: date, recordedAt: recordedAt, rating: min(max(rating, 0), 5),
        wouldReturn: wouldReturn.flatMap(WouldReturn.init(rawValue:)), matched: matched,
        tags: Set(tags.compactMap(VisitTag.init(rawValue:))), comment: comment, photo: nil)
    }
  }

  // MARK: Pending "Bora"

  nonisolated struct Pending: Codable, Equatable, Sendable {
    var id: String
    var restaurantId: String?
    var restaurantName: String
    var latitude: Double?
    var longitude: Double?
    var address: String?
    var cuisine: String
    var createdAt: Date

    init(_ pending: PendingBora) {
      id = pending.id
      restaurantId = pending.restaurantId
      restaurantName = pending.restaurantName
      latitude = pending.latitude
      longitude = pending.longitude
      address = pending.address
      cuisine = pending.cuisine.rawValue
      createdAt = pending.createdAt
    }

    private enum CodingKeys: String, CodingKey {
      case id, restaurantId, restaurantName, latitude, longitude, address, cuisine, createdAt
    }

    init(from decoder: any Decoder) throws {
      let values = try decoder.container(keyedBy: CodingKeys.self)
      id = try values.decode(String.self, forKey: .id)
      restaurantId = try values.decodeIfPresent(String.self, forKey: .restaurantId)
      restaurantName = try values.decode(String.self, forKey: .restaurantName)
      latitude = try values.decodeIfPresent(Double.self, forKey: .latitude)
      longitude = try values.decodeIfPresent(Double.self, forKey: .longitude)
      address = try values.decodeIfPresent(String.self, forKey: .address)
      cuisine = try values.decodeIfPresent(String.self, forKey: .cuisine) ?? Cuisine.outros.rawValue
      createdAt = try values.decode(Date.self, forKey: .createdAt)
    }

    var value: PendingBora {
      PendingBora(
        id: id, restaurantId: restaurantId, restaurantName: restaurantName, latitude: latitude,
        longitude: longitude, address: address, cuisine: Cuisine(rawValue: cuisine) ?? .outros,
        createdAt: createdAt)
    }
  }

  // MARK: Settings

  /// `AppSettings` of C1 without the local catalog marker. Every field is optional on
  /// reading, so one invalid or missing value never spoils the rest (BR24.11).
  nonisolated struct Settings: Codable, Equatable, Sendable {
    var city: String?
    var lastSource: String?
    var lastDistance: String?
    var lastCompany: String?
    var learningEnabled: Bool?
    var repeatLimit: Int?
    var onboardingDone: Bool?
    var v1NoticeSeen: Bool?

    init(_ settings: AppSettings) {
      city = settings.city
      lastSource = settings.lastSource.rawValue
      lastDistance = settings.lastDistance.rawValue
      lastCompany = settings.lastCompany.rawValue
      learningEnabled = settings.learningEnabled
      repeatLimit = settings.repeatLimit
      onboardingDone = settings.onboardingDone
      v1NoticeSeen = settings.v1NoticeSeen
    }

    private enum CodingKeys: String, CodingKey {
      case city, lastSource, lastDistance, lastCompany, learningEnabled, repeatLimit
      case onboardingDone, v1NoticeSeen
    }

    /// A value of the wrong type reads as absent.
    init(from decoder: any Decoder) throws {
      let values = try decoder.container(keyedBy: CodingKeys.self)
      city = try? values.decodeIfPresent(String.self, forKey: .city)
      lastSource = try? values.decodeIfPresent(String.self, forKey: .lastSource)
      lastDistance = try? values.decodeIfPresent(String.self, forKey: .lastDistance)
      lastCompany = try? values.decodeIfPresent(String.self, forKey: .lastCompany)
      learningEnabled = try? values.decodeIfPresent(Bool.self, forKey: .learningEnabled)
      repeatLimit = try? values.decodeIfPresent(Int.self, forKey: .repeatLimit)
      onboardingDone = try? values.decodeIfPresent(Bool.self, forKey: .onboardingDone)
      v1NoticeSeen = try? values.decodeIfPresent(Bool.self, forKey: .v1NoticeSeen)
    }
  }
}

// MARK: - v1 file (schemas 1 and 2), read only

nonisolated struct LegacyBackup: Codable, Equatable, Sendable {
  var schemaVersion: Int
  var createdAt: Date
  var restaurants: [LegacyPlace]
  var visits: [LegacyVisit]

  init(
    schemaVersion: Int, createdAt: Date, restaurants: [LegacyPlace], visits: [LegacyVisit]
  ) {
    self.schemaVersion = schemaVersion
    self.createdAt = createdAt
    self.restaurants = restaurants
    self.visits = visits
  }
}

nonisolated struct LegacyPlace: Codable, Equatable, Sendable {
  var id: String
  var name: String
  var category: String
  var address: String
  var city: String
  var tags: [String]
  var externalLink: String?
  var lat: Double
  var lng: Double
  var isFavorite: Bool
  var tripAdvisorURL: String?
  var iFoodURL: String?
  var ride99URL: String?
  var cuisine: String?
  var origin: String?
  var isArchived: Bool?

  init(
    id: String, name: String, category: String, address: String, city: String, tags: [String],
    lat: Double, lng: Double, isFavorite: Bool = false, externalLink: String? = nil,
    tripAdvisorURL: String? = nil, iFoodURL: String? = nil, ride99URL: String? = nil,
    cuisine: String? = nil, origin: String? = nil, isArchived: Bool? = nil
  ) {
    self.id = id
    self.name = name
    self.category = category
    self.address = address
    self.city = city
    self.tags = tags
    self.externalLink = externalLink
    self.lat = lat
    self.lng = lng
    self.isFavorite = isFavorite
    self.tripAdvisorURL = tripAdvisorURL
    self.iFoodURL = iFoodURL
    self.ride99URL = ride99URL
    self.cuisine = cuisine
    self.origin = origin
    self.isArchived = isArchived
  }

  private enum CodingKeys: String, CodingKey {
    case id, name, category, address, city, tags, externalLink, lat, lng, isFavorite
    case tripAdvisorURL, iFoodURL, ride99URL, cuisine, origin, isArchived
  }

  init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    id = try values.decode(String.self, forKey: .id)
    name = try values.decode(String.self, forKey: .name)
    category = try values.decodeIfPresent(String.self, forKey: .category) ?? ""
    address = try values.decodeIfPresent(String.self, forKey: .address) ?? ""
    city = try values.decodeIfPresent(String.self, forKey: .city) ?? ""
    tags = try values.decodeIfPresent([String].self, forKey: .tags) ?? []
    externalLink = try values.decodeIfPresent(String.self, forKey: .externalLink)
    lat = try values.decodeIfPresent(Double.self, forKey: .lat) ?? 0
    lng = try values.decodeIfPresent(Double.self, forKey: .lng) ?? 0
    isFavorite = try values.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
    tripAdvisorURL = try values.decodeIfPresent(String.self, forKey: .tripAdvisorURL)
    iFoodURL = try values.decodeIfPresent(String.self, forKey: .iFoodURL)
    ride99URL = try values.decodeIfPresent(String.self, forKey: .ride99URL)
    cuisine = try values.decodeIfPresent(String.self, forKey: .cuisine)
    origin = try values.decodeIfPresent(String.self, forKey: .origin)
    isArchived = try values.decodeIfPresent(Bool.self, forKey: .isArchived)
  }
}

nonisolated struct LegacyVisit: Codable, Equatable, Sendable {
  var id: UUID
  var restaurantId: String
  var dateVisited: Date
  var rating: Int
  var tags: [String]
  var note: String?
  var isMatch: Bool
  var wouldReturn: Bool

  init(
    id: UUID, restaurantId: String, dateVisited: Date, rating: Int, tags: [String], note: String?,
    isMatch: Bool, wouldReturn: Bool
  ) {
    self.id = id
    self.restaurantId = restaurantId
    self.dateVisited = dateVisited
    self.rating = rating
    self.tags = tags
    self.note = note
    self.isMatch = isMatch
    self.wouldReturn = wouldReturn
  }

  private enum CodingKeys: String, CodingKey {
    case id, restaurantId, dateVisited, rating, tags, note, isMatch, wouldReturn
  }

  init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    id = try values.decode(UUID.self, forKey: .id)
    restaurantId = try values.decode(String.self, forKey: .restaurantId)
    dateVisited = try values.decode(Date.self, forKey: .dateVisited)
    rating = try values.decodeIfPresent(Int.self, forKey: .rating) ?? 0
    tags = try values.decodeIfPresent([String].self, forKey: .tags) ?? []
    note = try values.decodeIfPresent(String.self, forKey: .note)
    isMatch = try values.decodeIfPresent(Bool.self, forKey: .isMatch) ?? false
    wouldReturn = try values.decodeIfPresent(Bool.self, forKey: .wouldReturn) ?? true
  }
}

// MARK: - What a file decodes to

nonisolated enum BackupContent: Equatable, Sendable {
  case current(BackupDocument)
  case legacy(LegacyBackup)
}

// MARK: - Import types

nonisolated enum ImportSource: Equatable, Sendable {
  case v1, v2
}

nonisolated enum ImportMode: Equatable, Sendable {
  case replace, merge
}

/// What the importation will do, known after the file passed validation and before the
/// choice of mode (BR24.7). Nothing is written while there is no mode.
nonisolated struct ImportPlan: Equatable, Sendable {
  var source: ImportSource
  var placeCount: Int
  var visitCount: Int
  var hasPendingBora: Bool
  /// Visits accepted as "Lugar removido" (BR24.9).
  var removedPlaceVisits: Int
  /// The file as the v2 model, converted if it came from the v1.
  var document: BackupDocument
  /// What "Substituir" writes when it differs from `document`: a v1 visit whose place only
  /// the local data had must become "Lugar removido" once that data is erased.
  var replaceDocument: BackupDocument?
  /// The "Lugar removido" count for "Substituir", when it differs from `removedPlaceVisits`.
  var removedPlaceVisitsOnReplace: Int?

  func document(for mode: ImportMode) -> BackupDocument {
    mode == .replace ? (replaceDocument ?? document) : document
  }

  func removedPlaceVisits(for mode: ImportMode) -> Int {
    mode == .replace ? (removedPlaceVisitsOnReplace ?? removedPlaceVisits) : removedPlaceVisits
  }
}

/// Why a file was refused. The messages are fixed text: never the file's content.
nonisolated enum ImportError: Error, Equatable, Sendable {
  case invalidFile, unsupportedVersion, tooLarge
  /// The places of the app could not be read, so a v1 file cannot be matched to them.
  case localDataUnreadable

  var message: String {
    switch self {
    case .invalidFile:
      "Não deu para ler este arquivo. Escolha um backup do Escolhe Aí."
    case .unsupportedVersion:
      "Este backup é de uma versão que o app não conhece. Atualize o app e tente de novo."
    case .tooLarge:
      "Este arquivo é grande demais para importar. Escolha outro backup."
    case .localDataUnreadable:
      "Não deu para ler os seus lugares agora. Nada foi importado. Tente de novo."
    }
  }

  var symbol: String {
    switch self {
    case .invalidFile: "doc.badge.exclamationmark"
    case .unsupportedVersion: "arrow.down.app"
    case .tooLarge: "externaldrive.badge.exclamationmark"
    case .localDataUnreadable: "exclamationmark.triangle"
    }
  }
}

nonisolated struct ImportOutcome: Equatable, Sendable {
  nonisolated enum Kind: Equatable, Sendable {
    case done, invalidFile, unsupportedVersion, interrupted
  }

  var kind: Kind
  var placesWritten = 0
  var visitsWritten = 0
  var removedPlaceVisits = 0

  static let interrupted = ImportOutcome(kind: .interrupted)

  var message: String {
    switch kind {
    case .done:
      "Pronto: \(CountText.places(placesWritten)) e \(CountText.visits(visitsWritten))."
    case .invalidFile:
      ImportError.invalidFile.message
    case .unsupportedVersion:
      ImportError.unsupportedVersion.message
    case .interrupted:
      "A importação não terminou. Seus dados atuais continuam como estavam."
    }
  }

  var symbol: String {
    switch kind {
    case .done: "checkmark.circle"
    case .invalidFile: ImportError.invalidFile.symbol
    case .unsupportedVersion: ImportError.unsupportedVersion.symbol
    case .interrupted: "exclamationmark.triangle"
    }
  }
}

/// What the writer applies, worked out by `ImportMerger`.
nonisolated struct ImportWrites: Equatable, Sendable {
  nonisolated enum PendingChange: Equatable, Sendable {
    case keep
    case set(PendingBora?)
  }

  var removeAll: Bool
  var places: [SavedPlace]
  var visits: [PlaceVisit]
  var pendingBora: PendingChange
}

/// The data already in the app that a merge needs to look at.
nonisolated struct LocalSnapshot: Equatable, Sendable {
  var places: [SavedPlace]
  var visits: [PlaceVisit]
  var pendingBora: PendingBora?
}
