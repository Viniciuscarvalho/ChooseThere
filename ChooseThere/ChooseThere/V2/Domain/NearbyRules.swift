//
//  NearbyRules.swift
//  ChooseThere V2
//
//  Pure rules of "Perto de mim": the query, the merge of the answers, the radius and the
//  cuisine of a result (BR11.6, BR12.1, BR12.2). Result texts are only data: nothing here
//  reads them as markup.
//

import Foundation

/// What is asked of Apple Maps; never stored.
nonisolated struct NearbyQuery: Equatable, Sendable {
  /// One search each; empty means restaurants in general.
  var terms: [Cuisine]
  var radiusMeters: Int
  var limitPerTerm = 25
}

/// The answer to one search, with the craving that was searched.
nonisolated struct NearbyBatch: Equatable, Sendable {
  var term: Cuisine?
  var results: [PlaceSnapshot]
}

/// One search of Apple Maps (contract C2), behind a protocol so a test can answer for it.
/// Named with `V2` because v1 already has a `NearbySearching`.
nonisolated protocol V2NearbySearching: Sendable {
  /// `term == nil` searches restaurants in general. Throws `.offline` without internet
  /// and `.searchFailed` for any other failure.
  func search(
    term: Cuisine?, around: Coordinate, radiusMeters: Int, limit: Int
  ) async throws(DrawError) -> [PlaceSnapshot]
}

nonisolated enum NearbyRules {
  /// Searches run in parallel; this keeps them bounded (NFR2.12).
  static let maximumQueries = 8
  /// "Any distance" never searches beyond this (BR12.2).
  static let widestRadius = 10_000

  static func query(for filters: DrawFilters) -> NearbyQuery {
    let terms = (filters.includedCuisines ?? [])
      .sorted { $0.sortOrder < $1.sortOrder }
      .prefix(maximumQueries)
    return NearbyQuery(
      terms: Array(terms), radiusMeters: filters.distance.meters.map(Int.init) ?? widestRadius)
  }

  /// The batches in order, each place once. A place found twice keeps the first cuisine.
  static func merge(_ batches: [NearbyBatch]) -> [PlaceSnapshot] {
    var merged: [PlaceSnapshot] = []
    for batch in batches {
      for result in batch.results {
        guard !merged.contains(where: { PlaceMatching.isSamePlace($0, result) }) else { continue }
        var place = result
        place.cuisine = cuisine(of: result, term: batch.term)
        merged.append(place)
      }
    }
    return merged
  }

  /// A result without a position cannot be placed, so it is dropped.
  static func within(_ results: [PlaceSnapshot], of position: Coordinate, meters: Int)
    -> [PlaceSnapshot]
  {
    results.filter { result in
      result.coordinate.map { position.distance(to: $0) <= Double(meters) } ?? false
    }
  }

  /// The craving searched, else what Apple Maps said, else the name rule, else Outros.
  static func cuisine(of result: PlaceSnapshot, term: Cuisine?) -> Cuisine {
    if let term { return term }
    if result.cuisine != .outros { return result.cuisine }
    return CuisineMapper.resolve(category: nil, name: result.name)
  }
}
