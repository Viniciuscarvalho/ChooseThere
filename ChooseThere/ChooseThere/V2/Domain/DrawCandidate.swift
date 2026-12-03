//
//  DrawCandidate.swift
//  ChooseThere V2
//
//  A place able to come out, from the list or from Apple Maps, and the reasons a draw may
//  have no result (BR11.1 to BR11.3, BR11.6, BR12.5). Only in memory, during a round.
//

import Foundation

nonisolated struct DrawCandidate: Equatable, Identifiable, Sendable {
  var id: String
  var snapshot: PlaceSnapshot
  /// `myList` when it is the same place as a saved or visited one (BR12.5).
  var source: PlaceSource
  var cuisine: Cuisine
  /// `false` only for an Apple Maps result not saved yet.
  var saved: Bool
  var neighborhood: String?
  var links: [String] = []
  var phone: String?
  var instagram: String?
  /// The chance of coming out, fixed when the round starts (BR8.4).
  var weight = 1.0

  var name: String { snapshot.name }

  /// A place of the person's list.
  init(place: SavedPlace, weight: Double = 1) {
    id = place.id
    snapshot = place.snapshot
    source = .myList
    cuisine = place.cuisine
    saved = true
    neighborhood = place.neighborhood
    links = place.links
    phone = place.phone
    instagram = place.instagram
    self.weight = weight
  }

  /// An Apple Maps result.
  init(
    id: String, result: PlaceSnapshot, source: PlaceSource, saved: Bool, weight: Double = 1
  ) {
    self.id = id
    snapshot = result
    self.source = source
    cuisine = result.cuisine
    self.saved = saved
    self.weight = weight
  }
}

// MARK: - Empty states

nonisolated enum LoosenFilter: Equatable, Sendable {
  case distance, excludedCuisine, includedCuisine
}

/// The filter whose removal frees the most places (BR11.1).
nonisolated struct LoosenSuggestion: Equatable, Sendable {
  var filter: LoosenFilter
  var freed: Int
}

nonisolated enum EmptyStateKind: Equatable, Sendable {
  case zeroResults, onlyWouldNotReturn, emptyList, noLocation, offline, searchFailed
}

/// Why the screen cannot draw; one at a time (BR11).
nonisolated struct EmptyState: Equatable, Sendable {
  var kind: EmptyStateKind
  /// Only with `zeroResults`.
  var loosen: LoosenSuggestion?

  init(kind: EmptyStateKind, loosen: LoosenSuggestion? = nil) {
    self.kind = kind
    self.loosen = loosen
  }

  var message: String {
    switch kind {
    case .zeroResults:
      guard let loosen else { return "Nenhum lugar bate com os filtros." }
      let places = loosen.freed == 1 ? "1 lugar entra" : "\(CountText.places(loosen.freed)) entram"
      return "Nenhum lugar bate com os filtros. Se tirar \(loosen.filter.phrase), \(places) na disputa."
    case .onlyWouldNotReturn:
      return "Só restam lugares que você marcou como não voltaria. Abra Visitas para mudar a avaliação."
    case .emptyList:
      return "Sua lista está vazia."
    case .noLocation:
      return "Sem a sua localização não dá para buscar perto de você. Ative nos Ajustes."
    case .offline:
      return "Sem internet e sua lista está vazia."
    case .searchFailed:
      return "Não deu para buscar perto de você. Seus filtros continuam como estavam."
    }
  }
}

extension LoosenFilter {
  nonisolated fileprivate var phrase: String {
    switch self {
    case .distance: "o limite de distância"
    case .excludedCuisine: "as vontades evitadas"
    case .includedCuisine: "as vontades incluídas"
    }
  }
}
