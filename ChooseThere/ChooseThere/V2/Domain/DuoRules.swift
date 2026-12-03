//
//  DuoRules.swift
//  ChooseThere V2
//
//  Pure rules of the two-person mode: the marks of each person, the session in memory and
//  how the two sets of marks combine (BR23.2, BR23.3, BR23.4). Nothing here is stored.
//

import Foundation

/// The marks of one person: cravings included and cuisines vetoed. A cuisine is never in
/// both sets.
nonisolated struct DuoMarks: Equatable, Sendable {
  private(set) var included: Set<Cuisine>
  private(set) var excluded: Set<Cuisine>

  /// A cuisine given in both sets stays vetoed.
  init(included: Set<Cuisine> = [], excluded: Set<Cuisine> = []) {
    self.included = included.subtracting(excluded)
    self.excluded = excluded
  }

  func state(of cuisine: Cuisine) -> CravingState {
    if excluded.contains(cuisine) { return .excluded }
    return included.contains(cuisine) ? .included : .neutral
  }

  /// One tap advances one state, as on the choosing screen.
  mutating func toggle(_ cuisine: Cuisine) {
    let next = state(of: cuisine).next
    included.remove(cuisine)
    excluded.remove(cuisine)
    switch next {
    case .neutral: break
    case .included: included.insert(cuisine)
    case .excluded: excluded.insert(cuisine)
    }
  }

  var isEmpty: Bool { included.isEmpty && excluded.isEmpty }

  /// The marks in the shape the choosing screen's filters take.
  var states: [Cuisine: CravingState] {
    var result: [Cuisine: CravingState] = [:]
    for cuisine in included { result[cuisine] = .included }
    for cuisine in excluded { result[cuisine] = .excluded }
    return result
  }
}

/// Where the mode is. It only moves forward: `first`, `handoff`, `second`, `result`; the
/// one way back is "Recomeçar" (BR23.2).
nonisolated enum DuoTurn: Equatable, Sendable {
  case first, handoff, second, result
}

/// Who the handoff screen passes the phone to.
nonisolated enum DuoHandoffTarget: Equatable, Sendable {
  case first, second
}

/// The mode in progress. Only in memory: never written, logged or exported (BR23.3).
nonisolated struct DuoSession: Equatable, Sendable {
  var id = UUID().uuidString
  var turn = DuoTurn.first
  var firstMarks = DuoMarks()
  var secondMarks = DuoMarks()
}

/// What to loosen when nothing comes out; a fixed value, never a cuisine or a person
/// (BR23.5).
nonisolated enum DuoLoosen: Equatable, Sendable {
  case cravings, cravingsAndDistance
}

nonisolated enum DuoResult: Equatable, Sendable {
  case ready(DrawFilters)
  case noCommonCraving(whatToLoosen: DuoLoosen)
}

nonisolated enum DuoCombining {
  /// Vetoes add up; cravings combine by intersection, or the one person's when only one
  /// marked; an empty result is `noCommonCraving`, never "everything". Of `base` only the
  /// source and the distance count (BR23.4).
  static func filters(first: DuoMarks, second: DuoMarks, base: DrawFilters) -> DuoResult {
    let excluded = first.excluded.union(second.excluded)
    let wants: Set<Cuisine>? =
      switch (first.included.isEmpty, second.included.isEmpty) {
      case (true, true): nil
      case (false, true): first.included
      case (true, false): second.included
      case (false, false): first.included.intersection(second.included)
      }
    var filters = DrawFilters(source: base.source, distance: base.distance)
    filters.excludedCuisines = excluded
    guard let wants else { return .ready(filters) }
    let effective = wants.subtracting(excluded)
    guard !effective.isEmpty else {
      return .noCommonCraving(
        whatToLoosen: base.distance.meters == nil ? .cravings : .cravingsAndDistance)
    }
    filters.includedCuisines = effective
    return .ready(filters)
  }
}
