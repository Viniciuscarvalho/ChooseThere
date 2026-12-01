//
//  LookAroundSnapshotService.swift
//  ChooseThere
//
//  Opportunistic Apple Look Around photo fetching — never called per-card.
//

import CoreLocation
import Foundation
import MapKit
import OSLog
import UIKit

/// Fetches an Apple Look Around snapshot for a restaurant's coordinates and persists it
/// via `RestaurantImageStore`.
///
/// Look Around coverage in São Paulo is partial and `MKLookAroundSnapshotter` is
/// rate-limited, so this must only ever be called opportunistically — from the
/// restaurant detail screen (`ResultView`, one restaurant at a time) or the explicit
/// "Buscar imagens (Look Around)" batch tool in Ajustes > Ferramentas. Never call this
/// per-card during list scrolling.
///
/// IMPORTANT: `MKLookAroundSnapshotter` renders Apple's attribution directly into the
/// returned image. Do not crop, cover, or otherwise obscure it — that violates Apple's
/// terms for Look Around imagery.
actor LookAroundSnapshotService {
  static let shared = LookAroundSnapshotService()

  private let logger = Logger(subsystem: "ChooseThere", category: "LookAroundSnapshot")
  private let imageStore: RestaurantImageStore

  init(imageStore: RestaurantImageStore = .shared) {
    self.imageStore = imageStore
  }

  /// Fetches a Look Around snapshot for `restaurant`'s coordinates, saves it to disk,
  /// and returns the filename to persist via `RestaurantRepository.updateImage(id:
  /// localFilename: source: "lookAround")`.
  ///
  /// Returns `nil` without throwing when there's simply no Look Around coverage at
  /// that location — that's the expected common case in São Paulo today, not an error
  /// worth surfacing to the user.
  func fetchSnapshot(for restaurant: Restaurant) async -> String? {
    let coordinate = CLLocationCoordinate2D(latitude: restaurant.lat, longitude: restaurant.lng)

    do {
      let sceneRequest = MKLookAroundSceneRequest(coordinate: coordinate)
      guard let scene = try await sceneRequest.scene else {
        logger.info("No Look Around scene for \(restaurant.id, privacy: .public).")
        return nil
      }

      let options = MKLookAroundSnapshotter.Options()
      options.size = CGSize(width: 800, height: 600)
      let snapshotter = MKLookAroundSnapshotter(scene: scene, options: options)
      let snapshot = try await snapshotter.snapshot

      guard let data = snapshot.image.jpegData(compressionQuality: 0.85) else {
        return nil
      }

      return await imageStore.save(data, forRestaurantId: restaurant.id)
    } catch {
      logger.info("Look Around fetch failed for \(restaurant.id, privacy: .public): \(error.localizedDescription)")
      return nil
    }
  }
}
