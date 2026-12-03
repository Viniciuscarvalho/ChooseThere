//
//  VisitAssessment.swift
//  ChooseThere V2
//
//  Pure rules of what the visits say about each place and of which places stay in the
//  draw (BR8.1 to BR8.4, BR8.6, BR8.7), plus the filters of the visit list (BR10.1).
//

import Foundation

// MARK: - History

/// Taste learned from the ratings, by cuisine and by place tag (BR8.3). Never persisted.
nonisolated struct LearnedWeights: Equatable, Sendable {
  var cuisine: [Cuisine: Double] = [:]
  var tags: [String: Double] = [:]
}

/// One read of the visits, summarized once so that counting, listing and drawing
/// reuse it (NFR2.8).
nonisolated struct VisitDigest: Sendable {
  /// The latest visit of each place (BR8.1, in the order of BR3.5).
  let latestByPlace: [String: PlaceVisit]
  /// Places visited, newest first, each one once (BR8.2).
  let recentPlaceIds: [String]
  let learned: LearnedWeights

  /// - Parameter existingPlaceIds: when given, the "Lugar removido" visit of an imported v1
  ///   backup (BR24.9) whose place is not there and that has no position weighs nothing.
  ///   Any other visit, including a v2 visit of a deleted place that never had a position,
  ///   follows the usual rules (BR8).
  init(_ visits: [PlaceVisit], calendar: Calendar, existingPlaceIds: Set<String>? = nil) {
    let counted =
      existingPlaceIds.map { ids in
        visits.filter {
          !VisitDigest.isRemovedPlaceOfAV1Backup($0) || ids.contains($0.restaurantId)
        }
      } ?? visits
    let ordered = VisitRules.latestFirst(counted, calendar: calendar)
    var latest: [String: PlaceVisit] = [:]
    var recent: [String] = []
    for visit in ordered where latest[visit.restaurantId] == nil {
      latest[visit.restaurantId] = visit
      recent.append(visit.restaurantId)
    }
    latestByPlace = latest
    recentPlaceIds = recent
    learned = VisitAssessment.learned(oldestFirst: ordered.reversed())
  }

  /// What `LegacyConverter` writes for a v1 visit whose place no file or list carried.
  private static func isRemovedPlaceOfAV1Backup(_ visit: PlaceVisit) -> Bool {
    visit.restaurantName == LegacyConverter.removedPlaceName && visit.latitude == nil
      && visit.longitude == nil
  }
}

// MARK: - Result

nonisolated struct PlaceAssessment: Equatable, Sendable {
  /// The latest visit says "não voltaria".
  var excludedByWouldNotReturn: Bool
  var isRecent: Bool
  var weight: Double
  /// "demorou" and "decepcionante" of the latest visit (BR8.7).
  var warnings: Set<VisitTag>
  var lastRating: Int?
}

nonisolated struct CandidateAssessment: Sendable {
  /// The places that take part in the draw, in the order they were given.
  var eligible: [SavedPlace]
  /// By place id, for every place that matches the filters.
  var assessments: [String: PlaceAssessment]
  /// Recent places came back because nothing else was left (BR8.6).
  var recentsReleased: Bool
  /// Places matched the filters and every one is marked "não voltaria".
  var onlyWouldNotReturn: Bool

  var count: DrawCount { DrawCount(value: eligible.count, includesRecents: recentsReleased) }
}

// MARK: - Rules

nonisolated enum VisitAssessment {
  private static let weightLimit = -5.0...5.0
  private static let minimumWeight = 0.1
  private static let warningTags: Set<VisitTag> = [.demorou, .decepcionante]

  static func assess(
    places: [SavedPlace], history: VisitDigest, settings: AppSettings, filters: DrawFilters,
    position: Coordinate?
  ) -> CandidateAssessment {
    let candidates = DrawRules.candidates(from: places, filters: filters, position: position)
    let recent = Set(history.recentPlaceIds.prefix(max(0, settings.repeatLimit)))
    var assessments: [String: PlaceAssessment] = [:]
    for place in candidates {
      let latest = history.latestByPlace[place.id]
      assessments[place.id] = PlaceAssessment(
        excludedByWouldNotReturn: latest?.wouldReturn == .no,
        isRecent: recent.contains(place.id),
        weight: settings.learningEnabled
          ? weight(of: place, learned: history.learned, lastRating: latest?.rating) : 1,
        warnings: latest?.tags.intersection(warningTags) ?? [],
        lastRating: latest?.rating)
    }
    let allowed = candidates.filter { assessments[$0.id]?.excludedByWouldNotReturn == false }
    let fresh = allowed.filter { assessments[$0.id]?.isRecent == false }
    let releasesRecents = fresh.isEmpty && !allowed.isEmpty
    return CandidateAssessment(
      eligible: releasesRecents ? allowed : fresh,
      assessments: assessments,
      recentsReleased: releasesRecents,
      onlyWouldNotReturn: allowed.isEmpty && !candidates.isEmpty)
  }

  static func weights(from visits: [PlaceVisit], calendar: Calendar) -> LearnedWeights {
    learned(oldestFirst: VisitRules.latestFirst(visits, calendar: calendar).reversed())
  }

  /// `nil` when the latest visit has nothing to warn about.
  static func warningLine(_ warnings: Set<VisitTag>) -> String? {
    switch (warnings.contains(.demorou), warnings.contains(.decepcionante)) {
    case (true, true): "Da última vez: demorou e foi decepcionante"
    case (true, false): "Da última vez: demorou"
    case (false, true): "Da última vez: decepcionante"
    case (false, false): nil
    }
  }

  /// Each rating moves the cuisine and the tags of the place, as they were on that visit,
  /// within the limits after every step.
  fileprivate static func learned(oldestFirst visits: some Sequence<PlaceVisit>) -> LearnedWeights {
    var weights = LearnedWeights()
    for visit in visits {
      let delta = delta(forRating: visit.rating)
      weights.cuisine[visit.cuisine] = clamped(weights.cuisine[visit.cuisine, default: 0] + delta)
      for tag in folded(visit.tagsOfPlace) {
        weights.tags[tag] = clamped(weights.tags[tag, default: 0] + delta)
      }
    }
    return weights
  }

  private static func weight(
    of place: SavedPlace, learned: LearnedWeights, lastRating: Int?
  ) -> Double {
    let tags = folded(place.tags).reduce(0) { $0 + learned.tags[$1, default: 0] }
    let base = max(minimumWeight, 1 + learned.cuisine[place.cuisine, default: 0] + tags)
    return (lastRating ?? 0) >= 4 ? base * 2 : base
  }

  /// 5 is +1, 4 is +0.5, 3 is 0, 2 is -0.5 and 1 is -1.
  private static func delta(forRating rating: Int) -> Double {
    Double(rating - 3) / 2
  }

  private static func clamped(_ value: Double) -> Double {
    min(max(value, weightLimit.lowerBound), weightLimit.upperBound)
  }

  /// Lowercased, once each, blank ones ignored.
  private static func folded(_ tags: [String]) -> Set<String> {
    Set(
      tags.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        .filter { !$0.isEmpty })
  }
}

// MARK: - Visit list filters

/// A filter looks at each visit on its own and keeps the order (BR10.1). Not persisted.
nonisolated enum VisitFilter: CaseIterable, Sendable {
  case todos, melhores, voltaria, combinou

  func apply(to visits: [PlaceVisit]) -> [PlaceVisit] {
    switch self {
    case .todos: visits
    case .melhores: visits.filter { $0.rating >= 4 }
    case .voltaria: visits.filter { $0.wouldReturn == .yes }
    case .combinou: visits.filter { $0.matched == true }
    }
  }
}
