//
//  Places.swift
//  ChooseThere V2
//
//  Positions, place snapshots and the single "same place" rule (BR1.4, contract C1).
//

import Foundation

nonisolated struct Coordinate: Equatable, Sendable {
  var latitude: Double
  var longitude: Double

  /// Straight-line distance in meters (haversine). The filter and the result both use it.
  func distance(to other: Coordinate) -> Double {
    let radians = Double.pi / 180
    let deltaLatitude = (other.latitude - latitude) * radians
    let deltaLongitude = (other.longitude - longitude) * radians
    let a =
      pow(sin(deltaLatitude / 2), 2)
      + cos(latitude * radians) * cos(other.latitude * radians) * pow(sin(deltaLongitude / 2), 2)
    return 2 * 6_371_000 * asin(min(1, sqrt(a)))
  }

  init(latitude: Double, longitude: Double) {
    self.latitude = latitude
    self.longitude = longitude
  }

  init?(latitude: Double?, longitude: Double?) {
    guard let latitude, let longitude else { return nil }
    self.init(latitude: latitude, longitude: longitude)
  }
}

/// What is kept about a place by something that outlives it.
nonisolated struct PlaceSnapshot: Equatable, Sendable {
  var restaurantId: String?
  var name: String
  var latitude: Double?
  var longitude: Double?
  var address: String?
  var cuisine: Cuisine

  var coordinate: Coordinate? { Coordinate(latitude: latitude, longitude: longitude) }
}

extension SavedPlace {
  nonisolated var coordinate: Coordinate? { Coordinate(latitude: latitude, longitude: longitude) }

  nonisolated var snapshot: PlaceSnapshot {
    PlaceSnapshot(
      restaurantId: id, name: name, latitude: latitude, longitude: longitude, address: address,
      cuisine: cuisine)
  }
}

nonisolated enum PlaceMatching {
  /// One name contains the other, ignoring case and accents, and they are under 200 m apart.
  /// Without both positions, or with an empty name, they are not the same place.
  static func isSamePlace(_ a: PlaceSnapshot, _ b: PlaceSnapshot) -> Bool {
    guard let first = a.coordinate, let second = b.coordinate, first.distance(to: second) < 200 else {
      return false
    }
    let left = folded(a.name)
    let right = folded(b.name)
    guard !left.isEmpty, !right.isEmpty else { return false }
    return left.contains(right) || right.contains(left)
  }

  private static func folded(_ name: String) -> String {
    name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "pt_BR"))
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }
}
