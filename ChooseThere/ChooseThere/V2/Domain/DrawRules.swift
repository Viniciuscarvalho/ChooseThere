//
//  DrawRules.swift
//  ChooseThere V2
//
//  Pure rules of choosing and drawing (BR2.2, BR2.3, BR3.1, BR3.3, BR3.4).
//

import Foundation

// MARK: - Filters and round (contract C2)

nonisolated enum CravingState: Sendable {
  case neutral, included, excluded

  /// Each tap advances one state.
  var next: CravingState {
    switch self {
    case .neutral: .included
    case .included: .excluded
    case .excluded: .neutral
    }
  }
}

nonisolated struct DrawFilters: Equatable, Sendable {
  var source = PlaceSource.myList
  var distance = DistanceLimit.km3
  /// `nil` means everything; an empty set means nothing.
  var includedCuisines: Set<Cuisine>?
  var excludedCuisines: Set<Cuisine> = []
  var onlyWantToGo = false
}

extension DrawFilters {
  /// No craving marked as included becomes `nil` (everything), never an empty set.
  nonisolated init(
    marks: [Cuisine: CravingState], distance: DistanceLimit, source: PlaceSource = .myList
  ) {
    let included = Set(marks.filter { $0.value == .included }.keys)
    self.init(
      source: source,
      distance: distance,
      includedCuisines: included.isEmpty ? nil : included,
      excludedCuisines: Set(marks.filter { $0.value == .excluded }.keys))
  }
}

nonisolated struct DrawCount: Equatable, Sendable {
  var value: Int
  var includesRecents: Bool
}

/// The count with the names that go beside it, at most `BoardLayout.maximumNames`.
nonisolated struct DrawPreview: Equatable, Sendable {
  var count: DrawCount
  var names: [String]
}

nonisolated struct DrawRound: Equatable, Identifiable, Sendable {
  var id: String = UUID().uuidString
  var filters: DrawFilters
  var candidates: [DrawCandidate]
  var current: DrawCandidate
  var reason: String
  /// Three at the start, none with a single candidate (BR14.4).
  var redrawsLeft = DrawRound.redrawLimit
  var shownIds: [String]
  var skippedIds: [String] = []
  var recentsReleased = false
  var usedOwnListBecauseOffline = false
  /// Shown before the current one, newest first, at most three (BR14.3).
  var lastShown: [DrawCandidate] = []

  static let redrawLimit = 3

  /// Candidates that did not come out yet and were not marked "Não hoje" (BR14.1).
  var available: [DrawCandidate] {
    candidates.filter { !shownIds.contains($0.id) && !skippedIds.contains($0.id) }
  }

  var canRedraw: Bool { redrawsLeft > 0 && !available.isEmpty }

  var isCurrentSkipped: Bool { skippedIds.contains(current.id) }
}

nonisolated enum DrawError: Error, Equatable, Sendable {
  case emptyList, noMatch, onlyWouldNotReturn, searchFailed, offline
  /// "Perto de mim" without permission or without a position (BR12.3).
  case noLocation
  /// A newer search took the place of this one; its answer is dropped.
  case superseded
  case data(DataStoreError)
}

// MARK: - Travel

nonisolated enum TravelMode: Equatable, Sendable {
  case walking, driving

  /// On foot up to 2 km, by car above (BR3.4).
  init(forMeters meters: Double) {
    self = meters <= 2_000 ? .walking : .driving
  }
}

nonisolated struct TravelTime: Equatable, Sendable {
  var minutes: Int
  var mode: TravelMode
}

// MARK: - Rules

nonisolated enum DrawRules {
  /// Distance applies only when both the person and the place have a position (BR2.2).
  static func candidates(
    from places: [SavedPlace], filters: DrawFilters, position: Coordinate?
  ) -> [SavedPlace] {
    places.filter { place in
      guard !place.archived, !filters.excludedCuisines.contains(place.cuisine) else { return false }
      if let included = filters.includedCuisines, !included.contains(place.cuisine) { return false }
      if filters.onlyWantToGo, !place.wantToGo { return false }
      if let limit = filters.distance.meters, let position, let coordinate = place.coordinate {
        return position.distance(to: coordinate) <= limit
      }
      return true
    }
  }

  /// The active filter whose removal frees the most places, with how many (BR11.1). A tie
  /// follows distance, avoided, included. `eligible` keeps out the places the visits
  /// exclude, so the number is what really comes out.
  static func loosen(
    places: [SavedPlace], filters: DrawFilters, position: Coordinate?,
    eligible: (SavedPlace) -> Bool = { _ in true }
  ) -> LoosenSuggestion? {
    func count(_ filters: DrawFilters) -> Int {
      candidates(from: places, filters: filters, position: position).filter(eligible).count
    }
    let current = count(filters)
    var options: [(LoosenFilter, DrawFilters)] = []
    if filters.distance.meters != nil {
      var loose = filters
      loose.distance = .any
      options.append((.distance, loose))
    }
    if !filters.excludedCuisines.isEmpty {
      var loose = filters
      loose.excludedCuisines = []
      options.append((.excludedCuisine, loose))
    }
    if filters.includedCuisines != nil {
      var loose = filters
      loose.includedCuisines = nil
      options.append((.includedCuisine, loose))
    }
    var best: LoosenSuggestion?
    for (filter, loose) in options {
      let freed = count(loose) - current
      if freed > (best?.freed ?? 0) { best = LoosenSuggestion(filter: filter, freed: freed) }
    }
    return best
  }

  // MARK: Round

  /// Another candidate, never one shown or marked, spending one re-draw (BR14.1).
  /// `nil` without re-draws or without places left.
  static func redraw(
    _ round: DrawRound, using generator: inout some RandomNumberGenerator
  ) -> DrawRound? {
    guard round.redrawsLeft > 0,
      let next = pick(from: round.available, weight: \.weight, using: &generator)
    else { return nil }
    var updated = advance(round, to: next)
    updated.redrawsLeft -= 1
    return updated
  }

  /// "Não hoje": the current place leaves the round (BR14.2). With re-draws it is
  /// replaced and one is spent; without, it only leaves the options.
  static func skip(
    _ round: DrawRound, using generator: inout some RandomNumberGenerator
  ) -> DrawRound {
    var marked = round
    if !marked.skippedIds.contains(marked.current.id) { marked.skippedIds.append(marked.current.id) }
    marked.lastShown.removeAll { $0.id == marked.current.id }
    return redraw(marked, using: &generator) ?? marked
  }

  /// Up to the last three that came out, newest first, without the marked ones (BR14.3).
  static func leftOut(_ round: DrawRound) -> [DrawCandidate] {
    Array(round.lastShown.filter { !round.skippedIds.contains($0.id) }.prefix(3))
  }

  /// Chooses one of "Os que saíram"; the current one takes its place there.
  static func select(_ candidate: DrawCandidate, in round: DrawRound) -> DrawRound {
    var updated = advance(round, to: candidate)
    updated.lastShown.removeAll { $0.id == candidate.id }
    updated.lastShown = Array(updated.lastShown.prefix(3))
    return updated
  }

  /// `next` becomes the current one; the one it replaces is left out, unless marked.
  private static func advance(_ round: DrawRound, to next: DrawCandidate) -> DrawRound {
    var updated = round
    if !round.skippedIds.contains(round.current.id) {
      updated.lastShown.insert(round.current, at: 0)
      updated.lastShown = Array(updated.lastShown.prefix(3))
    }
    updated.current = next
    if !updated.shownIds.contains(next.id) { updated.shownIds.append(next.id) }
    return updated
  }

  /// One candidate, with the chance given by its weight, decided before any animation
  /// (BR3.1, BR8.5). Without weights the chance is equal.
  static func pick<Item>(
    from candidates: [Item], weight: (Item) -> Double = { _ in 1 },
    using generator: inout some RandomNumberGenerator
  ) -> Item? {
    let weights = candidates.map(weight)
    let total = weights.reduce(0, +)
    guard total > 0 else { return nil }
    var point = Double.random(in: 0..<total, using: &generator)
    for (candidate, share) in zip(candidates, weights) {
      if point < share { return candidate }
      point -= share
    }
    // Only rounding can get here.
    return candidates.last
  }

  /// The first sentence that applies (BR3.3).
  static func reason(latest: PlaceVisit?, travel: TravelTime?) -> String {
    if let latest, latest.rating >= 4 { return "Você deu nota alta da última vez" }
    if latest == nil { return "Você ainda não foi" }
    if let travel { return "Fica a \(CountText.minutes(travel.minutes))" }
    return "Bate com o que você pediu"
  }
}

/// What the result screen shows; a missing datum disappears (BR3.4).
nonisolated struct ResultDetails: Equatable, Sendable {
  var name: String
  var sourceLine: String
  var distanceLine: String?
  /// Only what is filled in and safe to open (BR13.1).
  var links: [ResultLink]

  init(place: SavedPlace, position: Coordinate?, travel: TravelTime?) {
    self.init(candidate: DrawCandidate(place: place), position: position, travel: travel)
  }

  init(candidate: DrawCandidate, position: Coordinate?, travel: TravelTime?) {
    name = candidate.name
    links = LinkRules.links(of: candidate)
    let origin = candidate.source == .nearby ? "Perto de mim" : "Sua lista"
    sourceLine = [origin, candidate.cuisine.displayName, candidate.neighborhood]
      .compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " · ")
    guard let position, let coordinate = candidate.snapshot.coordinate else { return }
    let kilometers = (position.distance(to: coordinate) / 1_000)
      .formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "pt_BR")))
    let time = travel.map { "\($0.minutes) min \($0.mode == .walking ? "a pé" : "de carro")" }
    distanceLine = ["\(kilometers) km", time].compactMap(\.self).joined(separator: " · ")
  }
}
