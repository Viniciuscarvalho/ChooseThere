//
//  PlaceImageProvider.swift
//  ChooseThere V2
//
//  The picture of a place: read from the v1 image store, or made once from Look Around.
//  The picture is not part of the backup (NFR1.23). Nothing about the place reaches the
//  log (NFR9.29).
//

import CoreLocation
import Foundation
import MapKit
import OSLog
import UIKit

nonisolated struct PlaceImageProvider: ImageProviding {
  private let store: RestaurantImageStore

  init(store: RestaurantImageStore = .shared) {
    self.store = store
  }

  func image(for restaurantId: String) async -> Data? {
    await store.read(filename: RestaurantImageStore.filename(forRestaurantId: restaurantId))
  }

  /// Look Around has no coverage in many places: no scene is the usual answer, not an
  /// error.
  func generate(for place: PlaceSnapshot) async -> Data? {
    guard let restaurantId = place.restaurantId, let coordinate = place.coordinate else {
      return nil
    }
    do {
      let request = MKLookAroundSceneRequest(
        coordinate: CLLocationCoordinate2D(
          latitude: coordinate.latitude, longitude: coordinate.longitude))
      guard let scene = try await request.scene else { return nil }
      let options = MKLookAroundSnapshotter.Options()
      options.size = CGSize(width: 800, height: 600)
      let snapshot = try await MKLookAroundSnapshotter(scene: scene, options: options).snapshot
      guard let data = snapshot.image.jpegData(compressionQuality: 0.85) else { return nil }
      _ = await store.save(data, forRestaurantId: restaurantId)
      return data
    } catch {
      let nsError = error as NSError
      AppLog.places.info(
        "image \(nsError.domain, privacy: .public) \(nsError.code, privacy: .public)")
      return nil
    }
  }
}
