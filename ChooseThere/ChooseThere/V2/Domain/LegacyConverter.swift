//
//  LegacyConverter.swift
//  ChooseThere V2
//
//  The v1 backup (schemas 1 and 2) turned into the v2 document (BR24.8, BR24.9). A value
//  with no equivalent is dropped, never made up. Nothing from the v1 types is imported:
//  the file format is read by types of its own and the cuisine map is ported by value.
//

import Foundation

nonisolated enum LegacyConverter {
  static let removedPlaceName = "Lugar removido"

  struct Converted: Equatable, Sendable {
    /// For "Mesclar": a visit whose place the file lacks may use the local place.
    var document: BackupDocument
    /// Visits accepted as "Lugar removido" (BR24.9) when merging.
    var removedPlaceVisits: Int
    /// For "Substituir": the local places are erased, so only the file's places count.
    var replaceDocument: BackupDocument
    /// Visits accepted as "Lugar removido" when replacing.
    var removedPlaceVisitsOnReplace: Int
  }

  /// The v1 tag texts that exist among the six of the v2. "Voltaria" has no equivalent: it
  /// is the answer "sim" in `wouldReturn`.
  private static let tags: [String: VisitTag] = [
    "Bom custo-benefício": .bomCustoBeneficio,
    "Ambiente agradável": .ambienteAgradavel,
    "Atendimento excelente": .atendimentoExcelente,
    "Comida incrível": .comidaIncrivel,
    "Demorou": .demorou,
    "Decepcionante": .decepcionante,
  ]

  /// - Parameter localPlaces: the places already in the app, for visits whose place the file
  ///   does not carry. Only "Mesclar" can use them (fix 3).
  static func convert(_ legacy: LegacyBackup, localPlaces: [SavedPlace]) -> Converted {
    let places = legacy.restaurants.map(place)
    let merged = build(legacy, places: places, localPlaces: localPlaces)
    let replaced =
      localPlaces.isEmpty ? merged : build(legacy, places: places, localPlaces: [])
    return Converted(
      document: merged.document, removedPlaceVisits: merged.removed,
      replaceDocument: replaced.document, removedPlaceVisitsOnReplace: replaced.removed)
  }

  private static func build(
    _ legacy: LegacyBackup, places: [SavedPlace], localPlaces: [SavedPlace]
  ) -> (document: BackupDocument, removed: Int) {
    let fromFile = Dictionary(places.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let local = Dictionary(
      localPlaces.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

    var removed = 0
    let visits = legacy.visits.map { visit -> BackupDocument.Visit in
      let known = fromFile[visit.restaurantId] ?? local[visit.restaurantId]
      if known == nil { removed += 1 }
      return BackupDocument.Visit(self.visit(visit, place: known))
    }
    let document = BackupDocument(
      exportedAt: legacy.createdAt, restaurants: places.map(BackupDocument.Place.init),
      visits: visits, pendingBora: nil, settings: nil)
    return (document, removed)
  }

  private static func place(_ legacy: LegacyPlace) -> SavedPlace {
    let cuisine =
      legacy.cuisine.flatMap(Cuisine.init(rawValue:))
      ?? LegacyCuisine.resolve(category: legacy.category, tags: legacy.tags, name: legacy.name)
    let links = [legacy.externalLink, legacy.tripAdvisorURL, legacy.iFoodURL, legacy.ride99URL]
      .compactMap { $0 }.filter { !$0.isEmpty }
    return SavedPlace(
      id: legacy.id, name: legacy.name, cuisine: cuisine, category: legacy.category,
      tags: legacy.tags, address: legacy.address, neighborhood: nil, city: legacy.city,
      latitude: legacy.lat, longitude: legacy.lng, links: links, phone: nil, instagram: nil,
      wantToGo: legacy.isFavorite, origin: legacy.origin.flatMap(PlaceOrigin.init(rawValue:)) ?? .catalog,
      archived: legacy.isArchived ?? false)
  }

  private static func visit(_ legacy: LegacyVisit, place: SavedPlace?) -> PlaceVisit {
    PlaceVisit(
      id: legacy.id.uuidString.uppercased(), restaurantId: legacy.restaurantId,
      restaurantName: place?.name ?? removedPlaceName, latitude: place?.latitude,
      longitude: place?.longitude, cuisine: place?.cuisine ?? .outros,
      tagsOfPlace: place?.tags ?? [], date: legacy.dateVisited, recordedAt: legacy.dateVisited,
      rating: legacy.rating, wouldReturn: legacy.wouldReturn ? .yes : .no, matched: legacy.isMatch,
      tags: Set(legacy.tags.compactMap { tags[$0] }), comment: legacy.note, photo: nil)
  }
}

/// The v1 map from category, tags and name to a cuisine, ported by value: the v2 does not
/// import v1 types. `CuisineMapper` is the reference a test compares it with.
nonisolated enum LegacyCuisine {
  private static let categories: [String: Cuisine] = [
    "brasileira": .brasileira, "bar": .bar, "japanese": .japonesa, "brunch": .brunch,
    "italian": .italiana, "contemporary-fine": .contemporanea, "burger": .hamburguer,
    "cafe-dessert": .cafeteria, "arab-mediterranean": .arabe,
  ]

  private static let tags: [String: Cuisine] = [
    "brasileira": .brasileira, "nordestina": .brasileira, "tradicional": .brasileira,
    "regional": .brasileira,
    "bar": .bar, "drinks": .bar, "cocktails": .bar, "wine": .bar, "botequim": .bar, "boteco": .bar,
    "nightlife": .bar,
    "japanese": .japonesa, "asian": .japonesa, "sushi": .japonesa, "ramen": .japonesa,
    "izakaya": .japonesa, "yakitori": .japonesa, "korean": .japonesa, "chinese": .japonesa,
    "taiwanese": .japonesa, "dim-sum": .japonesa,
    "brunch": .brunch, "breakfast": .brunch, "bakery": .brunch, "deli": .brunch,
    "italian": .italiana, "italian-inspired": .italiana, "pizza": .italiana,
    "contemporary": .contemporanea, "fine-dining": .contemporanea, "grill": .contemporanea,
    "steakhouse": .contemporanea,
    "burger": .hamburguer,
    "coffee": .cafeteria, "dessert": .cafeteria, "chocolate": .cafeteria, "pastry": .cafeteria,
    "arab": .arabe, "mediterranean": .arabe,
  ]

  private static let nameTokens: [String: Cuisine] = [
    "sushi": .japonesa, "japones": .japonesa, "ramen": .japonesa, "temaki": .japonesa,
    "izakaya": .japonesa,
    "pizza": .italiana, "pizzaria": .italiana, "italiano": .italiana, "italiana": .italiana,
    "trattoria": .italiana,
    "burger": .hamburguer, "hamburgueria": .hamburguer, "hamburguer": .hamburguer,
    "padaria": .brunch, "bakery": .brunch,
    "cafe": .cafeteria, "cafeteria": .cafeteria,
    "churrascaria": .brasileira,
    "boteco": .bar, "bar": .bar, "pub": .bar,
    "arabe": .arabe, "libanes": .arabe, "sirio": .arabe,
  ]

  /// Category first, then the first known tag, then a word of the name, else "outros".
  static func resolve(category: String?, tags tagList: [String] = [], name: String = "") -> Cuisine {
    if let category, let mapped = categories[category.lowercased()] { return mapped }
    for tag in tagList {
      if let mapped = tags[tag.lowercased()] { return mapped }
    }
    let words = name.lowercased()
      .folding(options: [.diacriticInsensitive], locale: .current)
      .components(separatedBy: CharacterSet.alphanumerics.inverted)
      .filter { !$0.isEmpty }
    for word in words {
      if let mapped = nameTokens[word] { return mapped }
    }
    return .outros
  }
}
