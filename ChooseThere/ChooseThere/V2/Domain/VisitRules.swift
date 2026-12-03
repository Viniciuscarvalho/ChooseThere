//
//  VisitRules.swift
//  ChooseThere V2
//
//  Pure rules of the pending "Bora" and of visit records (BR3.5, BR4, BR5), and the
//  "Bora" action itself.
//

import Foundation

nonisolated enum VisitRules {
  /// A pending "Bora" lasts seven days (BR4.2).
  static let pendingLifetime: TimeInterval = 7 * 86_400

  static func isExpired(_ pending: PendingBora, now: Date) -> Bool {
    now.timeIntervalSince(pending.createdAt) >= pendingLifetime
  }

  /// Rating from 1 to 5, a day that is not in the future and a saved place (BR5.1, BR5.2).
  static func isValid(_ draft: VisitDraft, now: Date, calendar: Calendar) -> Bool {
    draft.place.restaurantId != nil
      && isValid(rating: draft.rating, date: draft.date, now: now, calendar: calendar)
  }

  /// The part of the rule an edit can break: the rating and the day.
  static func isValid(rating: Int, date: Date, now: Date, calendar: Calendar) -> Bool {
    (1...5).contains(rating)
      && calendar.startOfDay(for: date) <= calendar.startOfDay(for: now)
  }

  /// Newest day first; within a day, the newest record first (BR3.5).
  static func latestFirst(_ visits: [PlaceVisit], calendar: Calendar) -> [PlaceVisit] {
    // The day is computed once per visit: asking the calendar inside the comparison
    // costs much more with a long history.
    let dated: [(day: Date, visit: PlaceVisit)] = visits.map {
      (calendar.startOfDay(for: $0.date), $0)
    }
    let sorted = dated.sorted { first, second in
      guard first.day == second.day else { return first.day > second.day }
      return first.visit.recordedAt > second.visit.recordedAt
    }
    return sorted.map(\.visit)
  }

  /// Same saved id; without an id on either side, the "same place" rule (BR1.4).
  static func isSame(_ pending: PendingBora, as place: PlaceSnapshot) -> Bool {
    if let first = pending.restaurantId, let second = place.restaurantId {
      return first == second
    }
    let snapshot = PlaceSnapshot(
      restaurantId: pending.restaurantId, name: pending.restaurantName, latitude: pending.latitude,
      longitude: pending.longitude, address: pending.address, cuisine: pending.cuisine)
    return PlaceMatching.isSamePlace(snapshot, place)
  }
}

// MARK: - "Bora"

@MainActor
protocol MapsOpening {
  /// Returns whether Maps really opened.
  func open(_ place: PlaceSnapshot) async -> Bool
}

nonisolated enum BoraOutcome: Equatable, Sendable {
  case registered, mapsFailed, saveFailed
}

@MainActor
enum BoraFlow {
  /// The notification permission is settled first, while the app is still in front
  /// (BR9.1); any answer goes on. The pending "Bora" is written only after Maps opened
  /// (BR4.1).
  static func run(
    _ place: PlaceSnapshot, maps: any MapsOpening, draw: any DrawServing,
    reminder: (any ReminderScheduling)? = nil
  ) async -> BoraOutcome {
    await reminder?.requestPermissionIfUndetermined()
    guard await maps.open(place) else { return .mapsFailed }
    do {
      try draw.confirmBora(place)
    } catch {
      return .saveFailed
    }
    return .registered
  }
}
