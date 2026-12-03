//
//  MapKitPositionResolver.swift
//  ChooseThere V2
//
//  The position of a place typed by hand, found from its address (or name and city), with
//  a time limit. Nothing here ever stops a place from being saved: no answer is "no
//  position" (BR17.2, NFR2.16). Name, address and position never reach the log (NFR9.29).
//

import Foundation
import OSLog

nonisolated final class MapKitPositionResolver: PlaceResolving {
  /// Past this the search ends and the place is saved without a position.
  static let timeLimit = Duration.seconds(8)

  typealias Lookup = @Sendable (_ name: String, _ address: String, _ city: String) async throws
    -> Coordinate?

  private let timeLimit: Duration
  private let lookup: Lookup

  init(
    timeLimit: Duration = MapKitPositionResolver.timeLimit,
    lookup: @escaping Lookup = MapKitPositionResolver.mapKitLookup
  ) {
    self.timeLimit = timeLimit
    self.lookup = lookup
  }

  func position(address: String?, name: String, city: String) async -> Coordinate? {
    let address = address?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let lookup = lookup
    let timeLimit = timeLimit
    do {
      return try await withThrowingTaskGroup(of: Coordinate?.self) { group in
        group.addTask { try await lookup(name, address, city) }
        group.addTask {
          try await Task.sleep(for: timeLimit)
          throw URLError(.timedOut)
        }
        defer { group.cancelAll() }
        return try await group.next() ?? nil
      }
    } catch {
      let nsError = error as NSError
      AppLog.places.error(
        "position \(nsError.domain, privacy: .public) \(nsError.code, privacy: .public)")
      return nil
    }
  }

  /// The v1 resolver: the best match for the name and the address near the city.
  static let mapKitLookup: Lookup = { name, address, city in
    let result = try await MapKitPlaceResolver().resolve(
      name: name, address: address, city: city, state: "", currentLat: nil, currentLng: nil)
    guard let result else { return nil }
    return Coordinate(latitude: result.latitude, longitude: result.longitude)
  }
}
