//
//  PlacesRules.swift
//  ChooseThere V2
//
//  Pure rules of the Lugares and Quero ir lists: order, search and the one-cuisine
//  filter (BR16.1, BR19.4). No I/O.
//

import Foundation

/// What the Lugares tab shows now; only in memory (BR16.1).
nonisolated struct PlaceListQuery: Equatable, Sendable {
  var text = ""
  /// One cuisine at a time; `nil` shows them all.
  var cuisine: Cuisine?

  init(text: String = "", cuisine: Cuisine? = nil) {
    self.text = text
    self.cuisine = cuisine
  }

  /// No search and no filter: nothing to clear.
  var isClear: Bool {
    cuisine == nil && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
}

nonisolated enum PlacesRules {
  /// Without accents or case, for ordering and searching.
  static func fold(_ text: String) -> String {
    text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "pt_BR"))
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }

  /// Alphabetical, narrowed by the search and the cuisine (BR16.1). The folded name is
  /// worked out once per place, not once per comparison (NFR2.14).
  static func list(_ places: [SavedPlace], query: PlaceListQuery) -> [SavedPlace] {
    let needle = fold(query.text)
    var keyed: [(key: String, place: SavedPlace)] = []
    keyed.reserveCapacity(places.count)
    for place in places where !place.archived {
      if let cuisine = query.cuisine, place.cuisine != cuisine { continue }
      let key = fold(place.name)
      if !needle.isEmpty, !matches(needle, key: key, place: place) { continue }
      keyed.append((key, place))
    }
    keyed.sort { $0.key == $1.key ? $0.place.id < $1.place.id : $0.key < $1.key }
    return keyed.map(\.place)
  }

  /// Only the marked places, in the same order (BR19.4).
  static func wantToGo(_ places: [SavedPlace]) -> [SavedPlace] {
    list(places.filter(\.wantToGo), query: PlaceListQuery())
  }

  /// The filters of "Sortear daqui": only "Quero ir", from the person's list, with no
  /// distance and no cravings (BR19.6).
  static var wantToGoFilters: DrawFilters {
    DrawFilters(
      source: .myList, distance: .any, includedCuisines: nil, excludedCuisines: [],
      onlyWantToGo: true)
  }

  private static func matches(_ needle: String, key: String, place: SavedPlace) -> Bool {
    key.contains(needle)
      || fold(place.neighborhood ?? "").contains(needle)
      || fold(place.cuisine.displayName).contains(needle)
  }
}
