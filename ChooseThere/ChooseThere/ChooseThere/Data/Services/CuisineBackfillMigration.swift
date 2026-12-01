//
//  CuisineBackfillMigration.swift
//  ChooseThere
//
//  One-shot startup migration: persists a resolved Cuisine for any row missing one.
//

import Foundation
import OSLog
import SwiftData

/// Persists a resolved `Cuisine` for any `RestaurantModel` row whose `cuisineRaw` hasn't
/// been set yet.
///
/// Reading a `Restaurant` already falls back to `CuisineMapper` on the fly when
/// `cuisineRaw` is nil (see `Restaurant.init(from:)`), so this migration isn't required
/// for correctness today — it exists so that resolution is computed once and persisted
/// rather than recomputed on every fetch, and so a future feature that filters via a
/// SwiftData predicate directly on `cuisineRaw` has something to query. In practice this
/// only ever touches rows inserted by `RestaurantSeeder`'s embedded-data fallback (used
/// when `Restaurants.json` can't be found/parsed) — every other insertion path already
/// resolves and persists `cuisineRaw` at creation time.
enum CuisineBackfillMigration {
  private static let logger = Logger(subsystem: "ChooseThere", category: "CuisineBackfill")

  static func runIfNeeded(context: ModelContext) {
    do {
      let descriptor = FetchDescriptor<RestaurantModel>(predicate: #Predicate { $0.cuisineRaw == nil })
      let rows = try context.fetch(descriptor)
      guard !rows.isEmpty else { return }

      for model in rows {
        let cuisine = CuisineMapper.resolve(category: model.category, tags: model.tags, name: model.name)
        model.cuisineRaw = cuisine.rawValue
      }
      try context.save()
      logger.info("Cuisine backfill: resolved \(rows.count) restaurant(s).")
    } catch {
      logger.error("Cuisine backfill failed: \(error.localizedDescription)")
    }
  }
}
