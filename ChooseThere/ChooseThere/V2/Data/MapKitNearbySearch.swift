//
//  MapKitNearbySearch.swift
//  ChooseThere V2
//
//  One `MKLocalSearch` behind `V2NearbySearching`, with a time limit (contract C2). The
//  position and the search term never reach the log (NFR9.22).
//

import CoreLocation
import Foundation
import MapKit
import OSLog

nonisolated final class MapKitNearbySearch: V2NearbySearching {
  /// Past this the search fails instead of leaving the screen waiting.
  static let timeLimit = Duration.seconds(8)

  private let timeLimit: Duration

  init(timeLimit: Duration = MapKitNearbySearch.timeLimit) {
    self.timeLimit = timeLimit
  }

  func search(
    term: Cuisine?, around: Coordinate, radiusMeters: Int, limit: Int
  ) async throws(DrawError) -> [PlaceSnapshot] {
    let timeLimit = timeLimit
    do {
      return try await withThrowingTaskGroup(of: [PlaceSnapshot].self) { group in
        group.addTask { try await Self.perform(term, around, radiusMeters, limit) }
        group.addTask {
          try await Task.sleep(for: timeLimit)
          throw URLError(.timedOut)
        }
        defer { group.cancelAll() }
        return try await group.next() ?? []
      }
    } catch {
      let failure = Self.classify(error)
      let nsError = error as NSError
      AppLog.nearby.error(
        "search \(String(describing: failure), privacy: .public) \(nsError.domain, privacy: .public) \(nsError.code, privacy: .public)"
      )
      throw failure
    }
  }

  private static func perform(
    _ term: Cuisine?, _ position: Coordinate, _ radius: Int, _ limit: Int
  ) async throws -> [PlaceSnapshot] {
    let request = MKLocalSearch.Request()
    request.naturalLanguageQuery = (term ?? .outros).appleMapsQuery
    request.region = MKCoordinateRegion(
      center: CLLocationCoordinate2D(latitude: position.latitude, longitude: position.longitude),
      latitudinalMeters: Double(radius) * 2, longitudinalMeters: Double(radius) * 2)
    request.resultTypes = .pointOfInterest
    do {
      let response = try await MKLocalSearch(request: request).start()
      return response.mapItems.prefix(limit).compactMap(snapshot(from:))
    } catch let error as MKError where error.code == .placemarkNotFound {
      return []
    }
  }

  /// A result without a name or a position is not a place to draw.
  static func snapshot(from item: MKMapItem) -> PlaceSnapshot? {
    guard let name = item.name, !name.trimmingCharacters(in: .whitespaces).isEmpty else {
      return nil
    }
    let coordinate = item.placemark.coordinate
    guard CLLocationCoordinate2DIsValid(coordinate) else { return nil }
    let category = item.pointOfInterestCategory
    let cuisine =
      CuisineMapper.fromPOICategory(
        cafe: category == .cafe, bakery: category == .bakery,
        breweryOrWineryOrNightlife: category == .brewery || category == .winery
          || category == .nightlife) ?? .outros
    return PlaceSnapshot(
      name: name, latitude: coordinate.latitude, longitude: coordinate.longitude,
      address: item.placemark.title, cuisine: cuisine)
  }

  /// No internet is its own failure (BR12.4); everything else is a failed search.
  static func classify(_ error: any Error) -> DrawError {
    if let url = error as? URLError {
      switch url.code {
      case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed,
        .internationalRoamingOff:
        return .offline
      default:
        return .searchFailed
      }
    }
    let ns = error as NSError
    if ns.domain == NSURLErrorDomain,
      [NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost].contains(ns.code)
    {
      return .offline
    }
    return .searchFailed
  }
}
