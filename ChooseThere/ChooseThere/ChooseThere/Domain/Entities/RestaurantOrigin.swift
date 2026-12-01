//
//  RestaurantOrigin.swift
//  ChooseThere
//
//  Provenance of a restaurant row — drives the seeder's upsert scope and delete semantics.
//

import Foundation

/// Where a restaurant's row originated from.
///
/// This is NOT the same concept as `DataSource` (`NearbyDisplayable.swift`), which is a
/// UI-facing label for "where is this currently being shown from" (Minha Base vs. Apple
/// Maps results). `RestaurantOrigin` is permanent persistence provenance and drives two
/// pieces of logic that must never be confused:
///
/// - `RestaurantSeeder`'s upsert only ever touches `origin == .seed` rows — a user-created
///   or Apple-Maps-saved restaurant is never inserted, updated, or resurrected by reseeding.
/// - `delete(id:)` archives `.seed` rows (so a future reseed can't bring back something the
///   user deliberately removed) but hard-deletes `.user`/`.appleMaps` rows for real.
enum RestaurantOrigin: String, Codable, Sendable {
  /// Bundled with the app via `Restaurants.json`.
  case seed
  /// Created manually by the user via the restaurant editor.
  case user
  /// Saved from an Apple Maps ("Perto de mim") search result.
  case appleMaps
}
