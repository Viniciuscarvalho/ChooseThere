//
//  LocationService.swift
//  ChooseThere V2
//
//  Permission, one-shot position and travel time (contract C2). The position stays in
//  memory only (NFR1.5).
//

import CoreLocation
import MapKit
import Observation
import OSLog

/// What `LocationService` needs from the system, so tests can answer for it.
@MainActor
protocol LocationSource: AnyObject {
  var authorization: LocationAuthorization { get }
  var onAuthorizationChange: (() -> Void)? { get set }
  /// Called with `nil` when the system cannot give a position.
  var onPosition: ((Coordinate?) -> Void)? { get set }
  func requestPermission()
  func requestPosition()
}

@MainActor
@Observable
final class LocationService: LocationProviding {
  /// Seconds from one point to another by the given mode. Throws when there is no route.
  typealias Estimate = (Coordinate, Coordinate, TravelMode) async throws -> TimeInterval

  private(set) var authorization: LocationAuthorization
  private(set) var lastKnownPosition: Coordinate?

  @ObservationIgnored private let source: any LocationSource
  @ObservationIgnored private let estimate: Estimate
  @ObservationIgnored private var waiters: [CheckedContinuation<Coordinate?, Never>] = []

  var waiterCount: Int { waiters.count }

  init(
    source: any LocationSource = CoreLocationSource(),
    estimate: @escaping Estimate = LocationService.systemEstimate
  ) {
    self.source = source
    self.estimate = estimate
    authorization = source.authorization
    source.onAuthorizationChange = { [weak self] in self?.authorizationChanged() }
    source.onPosition = { [weak self] in self?.received($0) }
  }

  func requestPermission() {
    guard authorization == .notDetermined else { return }
    source.requestPermission()
  }

  /// Asks the system once; concurrent callers share the same answer.
  func position() async -> Coordinate? {
    guard authorization == .authorized else { return nil }
    return await withCheckedContinuation { continuation in
      waiters.append(continuation)
      if waiters.count == 1 {
        source.requestPosition()
      }
    }
  }

  func travelTime(to destination: Coordinate) async -> TravelTime? {
    guard let origin = lastKnownPosition else { return nil }
    let mode = TravelMode(forMeters: origin.distance(to: destination))
    do {
      let seconds = try await estimate(origin, destination, mode)
      return TravelTime(minutes: max(1, Int((seconds / 60).rounded())), mode: mode)
    } catch {
      let error = error as NSError
      AppLog.location.debug(
        "travel time failed: \(error.domain, privacy: .public) \(error.code, privacy: .public)")
      return nil
    }
  }

  private func authorizationChanged() {
    authorization = source.authorization
    if authorization != .authorized {
      lastKnownPosition = nil
      resume(with: nil)
    }
  }

  private func received(_ position: Coordinate?) {
    if let position {
      lastKnownPosition = position
    } else {
      AppLog.location.debug("the system gave no position")
    }
    resume(with: position)
  }

  private func resume(with position: Coordinate?) {
    let pending = waiters
    waiters = []
    for waiter in pending {
      waiter.resume(returning: position)
    }
  }

  private static func systemEstimate(
    from origin: Coordinate, to destination: Coordinate, mode: TravelMode
  ) async throws -> TimeInterval {
    let request = MKDirections.Request()
    request.source = mapItem(origin)
    request.destination = mapItem(destination)
    request.transportType = mode == .walking ? .walking : .automobile
    return try await MKDirections(request: request).calculateETA().expectedTravelTime
  }

  private static func mapItem(_ coordinate: Coordinate) -> MKMapItem {
    MKMapItem(
      placemark: MKPlacemark(
        coordinate: CLLocationCoordinate2D(
          latitude: coordinate.latitude, longitude: coordinate.longitude)))
  }
}

/// CoreLocation, asked for one position at a time and never continuously.
@MainActor
final class CoreLocationSource: NSObject, LocationSource, CLLocationManagerDelegate {
  var onAuthorizationChange: (() -> Void)?
  var onPosition: ((Coordinate?) -> Void)?

  private let manager = CLLocationManager()

  override init() {
    super.init()
    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
  }

  var authorization: LocationAuthorization {
    switch manager.authorizationStatus {
    case .notDetermined: .notDetermined
    case .authorizedAlways, .authorizedWhenInUse: .authorized
    default: .denied
    }
  }

  func requestPermission() {
    manager.requestWhenInUseAuthorization()
  }

  func requestPosition() {
    manager.requestLocation()
  }

  // The system calls these outside the main actor; they hop back before touching state.

  nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    Task { @MainActor [weak self] in
      self?.onAuthorizationChange?()
    }
  }

  nonisolated func locationManager(
    _ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]
  ) {
    let position = locations.last.map {
      Coordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude)
    }
    Task { @MainActor [weak self] in
      self?.onPosition?(position)
    }
  }

  nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
    let code = (error as NSError).code
    AppLog.location.debug("position failed: \(code, privacy: .public)")
    Task { @MainActor [weak self] in
      self?.onPosition?(nil)
    }
  }
}
