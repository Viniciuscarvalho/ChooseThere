//
//  CuisineMapper.swift
//  ChooseThere
//
//  Resolves the legacy free-form category/tag vocabulary into a canonical Cuisine.
//

import Foundation

/// Resolves free-form `category`/`tags`/`name` strings — still what's stored on
/// `RestaurantModel` and what Apple Maps or a user can produce at runtime — into a
/// single canonical `Cuisine`.
///
/// Priority is **category → tags → name tokens → `.outros`**, and this order is not
/// arbitrary: the seed data itself contradicts category and tags for several rows
/// (e.g. "Yakitori (boteco raiz japonês)" has category `japanese` but tag `boteco`;
/// several izakayas have category `bar` but tag `japanese`). Category reflects a
/// deliberate curatorial choice; tags are informal and inconsistent, so they can only
/// ever be a fallback.
nonisolated enum CuisineMapper {
  /// `category` (raw JSON/DB value, lowercased) -> `Cuisine`. Exactly 1:1 against the
  /// 9 categories present in the 115-row seed data — verified with zero ambiguity and
  /// zero residue.
  private static let categoryMap: [String: Cuisine] = [
    "brasileira": .brasileira,
    "bar": .bar,
    "japanese": .japonesa,
    "brunch": .brunch,
    "italian": .italiana,
    "contemporary-fine": .contemporanea,
    "burger": .hamburguer,
    "cafe-dessert": .cafeteria,
    "arab-mediterranean": .arabe,
  ]

  /// `tag` (lowercased) -> `Cuisine`, covering all 45 tags present in the seed data.
  /// The 6 non-cuisine "meta" tags (`pinned`, `hotel`, `shopping`, `view`,
  /// `pet-friendly`, `classic`) are intentionally absent — they carry no cuisine
  /// meaning, so a restaurant relying on one of them alone falls through to `.outros`.
  private static let tagMap: [String: Cuisine] = [
    // brasileira
    "brasileira": .brasileira, "nordestina": .brasileira, "tradicional": .brasileira, "regional": .brasileira,
    // bar e boteco
    "bar": .bar, "drinks": .bar, "cocktails": .bar, "wine": .bar, "botequim": .bar, "boteco": .bar, "nightlife": .bar,
    // japonesa e asiática
    "japanese": .japonesa, "asian": .japonesa, "sushi": .japonesa, "ramen": .japonesa, "izakaya": .japonesa,
    "yakitori": .japonesa, "korean": .japonesa, "chinese": .japonesa, "taiwanese": .japonesa, "dim-sum": .japonesa,
    // brunch e padaria
    "brunch": .brunch, "breakfast": .brunch, "bakery": .brunch, "deli": .brunch,
    // italiana
    "italian": .italiana, "italian-inspired": .italiana, "pizza": .italiana,
    // contemporânea
    "contemporary": .contemporanea, "fine-dining": .contemporanea, "grill": .contemporanea, "steakhouse": .contemporanea,
    // hambúrguer
    "burger": .hamburguer,
    // cafeteria e doces
    "coffee": .cafeteria, "dessert": .cafeteria, "chocolate": .cafeteria, "pastry": .cafeteria,
    // árabe e mediterrânea
    "arab": .arabe, "mediterranean": .arabe,
  ]

  /// Whole-word token (diacritic-folded, lowercased) found in a restaurant's `name` ->
  /// `Cuisine`. Last-resort fallback for restaurants with no usable category/tags at
  /// all — e.g. a raw Apple Maps result before `categoryHint` mapping runs, or a
  /// manually-typed user entry.
  private static let nameTokenMap: [String: Cuisine] = [
    "sushi": .japonesa, "japones": .japonesa, "ramen": .japonesa, "temaki": .japonesa, "izakaya": .japonesa,
    "pizza": .italiana, "pizzaria": .italiana, "italiano": .italiana, "italiana": .italiana, "trattoria": .italiana,
    "burger": .hamburguer, "hamburgueria": .hamburguer, "hamburguer": .hamburguer,
    "padaria": .brunch, "bakery": .brunch,
    "cafe": .cafeteria, "cafeteria": .cafeteria,
    "churrascaria": .brasileira,
    "boteco": .bar, "bar": .bar, "pub": .bar,
    "arabe": .arabe, "libanes": .arabe, "sirio": .arabe,
  ]

  /// Resolves a single canonical `Cuisine` for the given data, in priority order:
  /// `category` first, then the first matching `tag`, then whole-word tokens in
  /// `name`, defaulting to `.outros` when nothing matches.
  static func resolve(category: String?, tags: [String] = [], name: String = "") -> Cuisine {
    if let category, let mapped = categoryMap[category.lowercased()] {
      return mapped
    }

    for tag in tags {
      if let mapped = tagMap[tag.lowercased()] {
        return mapped
      }
    }

    for token in nameTokens(of: name) {
      if let mapped = nameTokenMap[token] {
        return mapped
      }
    }

    return .outros
  }

  /// Maps an `MKPointOfInterestCategory` display bucket to a `Cuisine`, when Apple
  /// Maps' own POI classification is confident enough to be useful. Returns `nil` for
  /// the generic `.restaurant` case (and anything not covered) so callers fall back to
  /// `resolve(category:tags:name:)`'s name-token pass instead of collapsing everything
  /// into `.outros`.
  static func fromPOICategory(cafe: Bool, bakery: Bool, breweryOrWineryOrNightlife: Bool) -> Cuisine? {
    if cafe { return .cafeteria }
    if bakery { return .brunch }
    if breweryOrWineryOrNightlife { return .bar }
    return nil
  }

  private static func nameTokens(of name: String) -> [String] {
    name
      .lowercased()
      .folding(options: [.diacriticInsensitive], locale: .current)
      .components(separatedBy: CharacterSet.alphanumerics.inverted)
      .filter { !$0.isEmpty }
  }
}
