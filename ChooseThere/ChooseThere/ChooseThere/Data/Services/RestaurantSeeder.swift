//
//  RestaurantSeeder.swift
//  ChooseThere
//
//  Created by Vinicius Carvalho Marques on 12/18/25.
//

import Foundation
import SwiftData
import OSLog

// Helper class to find bundle
private class BundleFinder {}

/// Seeds `RestaurantModel` from bundled `Restaurants.json`.
///
/// IMPORTANT — data-loss history: the old implementation kept the catalog "complete" by
/// deleting and reinserting every restaurant whenever the row count fell between 1 and 99
/// (`forceReseed`, triggered automatically). That was harmless when the catalog was
/// read-only, but the moment restaurants became deletable it meant removing even a
/// handful of seeded restaurants — or restoring a partial backup — would silently wipe
/// the entire catalog, including anything the user had added, on the very next launch.
///
/// This implementation instead does a version-gated **upsert scoped to `origin == "seed"`
/// rows only**, keyed by id:
/// - user-created and Apple-Maps-saved restaurants (`origin != "seed"`) are never
///   touched — not inserted, not updated, not deleted;
/// - a seed row the user deleted stays archived (`isArchived == true`) and is never
///   resurrected, because the upsert only refreshes curatorial fields on rows it finds,
///   it never un-archives them;
/// - nothing is ever deleted automatically. The old `forceReseed` behavior still exists,
///   but only as an explicit, user-triggered tool (see `forceReseed(context:)`), and even
///   then it only removes seed-origin rows.
enum RestaurantSeeder {
  private static let logger = Logger(subsystem: "ChooseThere", category: "Seeder")

  /// Bump whenever `Restaurants.json`'s curatorial content changes (restaurants added,
  /// corrected, or removed) so `seedIfNeeded` re-runs the upsert on existing installs.
  /// Do not bump for no-op/cosmetic changes — every bump re-touches every seed row.
  static let currentSeedVersion = 1

  /// Runs the upsert only if the bundled catalog version is newer than what this install
  /// has already applied. Safe to call on every launch — cheap no-op once caught up.
  static func seedIfNeeded(context: ModelContext) {
    guard AppSettingsStorage.seedVersion < currentSeedVersion else {
      logger.info("Seed up to date at version \(AppSettingsStorage.seedVersion).")
      return
    }
    upsertFromJSON(context: context)
    AppSettingsStorage.seedVersion = currentSeedVersion
  }

  /// Explicit, user-triggered full reseed: deletes every **seed-origin** restaurant and
  /// reinserts fresh from `Restaurants.json`. User-created and Apple-Maps-saved
  /// restaurants (`origin != "seed"`) are always preserved. Exposed for a "Restaurar
  /// catálogo" tool in Ajustes; never called automatically.
  ///
  /// Unlike the automatic upsert in `seedIfNeeded`, this DOES bring back any seed
  /// restaurant the user had previously deleted (archived) — that is the whole point of
  /// an explicit "restore catalog" action. Make sure the UI warns about this.
  static func forceReseed(context: ModelContext) {
    do {
      let seedOrigin = RestaurantOrigin.seed.rawValue
      let descriptor = FetchDescriptor<RestaurantModel>(predicate: #Predicate { $0.origin == seedOrigin })
      let existingSeedRows = try context.fetch(descriptor)
      logger.info("Force reseed: deleting \(existingSeedRows.count) seed-origin restaurant(s); other origins preserved.")
      for model in existingSeedRows {
        context.delete(model)
      }
      try context.save()

      upsertFromJSON(context: context)
      AppSettingsStorage.seedVersion = currentSeedVersion
    } catch {
      logger.error("Force reseed failed: \(error.localizedDescription)")
    }
  }

  // MARK: - Upsert

  /// Inserts new bundled restaurants and refreshes curatorial fields on existing
  /// seed-origin rows, matched by id. Never overwrites `isFavorite`, the rating
  /// snapshot, imaging fields, or `isArchived` on a row it finds — those are entirely
  /// user/visit-driven state, not catalog content.
  ///
  /// Not `private`: `RestaurantSeederTests` calls this directly to exercise the upsert
  /// policy (preserves non-seed rows, never resurrects an archived seed row) without
  /// depending on `currentSeedVersion`, which `seedIfNeeded`'s public entry point gates on.
  static func upsertFromJSON(context: ModelContext) {
    guard let decoded = loadBundledRestaurants() else {
      logger.warning("Restaurants.json not found or unreadable. Falling back to embedded seed.")
      seedFromEmbeddedDataIfEmpty(context: context)
      return
    }

    do {
      let seedOrigin = RestaurantOrigin.seed.rawValue
      let descriptor = FetchDescriptor<RestaurantModel>(predicate: #Predicate { $0.origin == seedOrigin })
      var existingSeedByID = Dictionary(
        uniqueKeysWithValues: try context.fetch(descriptor).map { ($0.id, $0) }
      )

      var inserted = 0
      var updated = 0

      for dto in decoded.restaurants {
        let cuisine = dto.cuisine.flatMap(Cuisine.init(rawValue:))
          ?? CuisineMapper.resolve(category: dto.category, tags: dto.tags, name: dto.name)

        if let existing = existingSeedByID.removeValue(forKey: dto.id) {
          existing.name = dto.name
          existing.category = dto.category
          existing.address = dto.address
          existing.city = dto.city
          existing.state = dto.state
          existing.tags = dto.tags
          existing.notes = dto.notes
          if let lat = dto.lat { existing.lat = lat }
          if let lng = dto.lng { existing.lng = lng }
          existing.cuisineRaw = cuisine.rawValue
          if let signatureDish = dto.signatureDish {
            existing.signatureDish = signatureDish
          }
          updated += 1
        } else {
          let model = RestaurantModel(
            id: dto.id,
            name: dto.name,
            category: dto.category,
            address: dto.address,
            city: dto.city,
            state: dto.state,
            tags: dto.tags,
            notes: dto.notes,
            externalLink: dto.externalLink,
            lat: dto.lat ?? 0,
            lng: dto.lng ?? 0,
            cuisineRaw: cuisine.rawValue,
            origin: seedOrigin,
            signatureDish: dto.signatureDish
          )
          context.insert(model)
          inserted += 1
        }
      }

      // Anything left in existingSeedByID is a seed row no longer present in the
      // bundled JSON (e.g. removed in a catalog update). Left untouched deliberately —
      // the user may have favorited or rated it, so silently deleting it would be a
      // second, quieter version of the same data-loss bug this rewrite fixes.

      try context.save()
      logger.info("Seed upsert completed: \(inserted) inserted, \(updated) updated (\(decoded.restaurants.count) total in JSON).")
    } catch {
      logger.error("Seed upsert failed: \(error.localizedDescription)")
    }
  }

  /// Loads and decodes `Restaurants.json`, trying multiple bundle lookup strategies.
  private static func loadBundledRestaurants() -> RestaurantsResponse? {
    var data: Data?

    // Try 1: Bundle main
    if let bundleUrl = Bundle.main.url(forResource: "Restaurants", withExtension: "json") {
      data = try? Data(contentsOf: bundleUrl)
      if data != nil {
        logger.info("Loaded Restaurants.json from main bundle.")
      }
    }

    // Try 2: Bundle for class
    if data == nil, let bundleUrl = Bundle(for: BundleFinder.self).url(forResource: "Restaurants", withExtension: "json") {
      data = try? Data(contentsOf: bundleUrl)
      if data != nil {
        logger.info("Loaded Restaurants.json from class bundle.")
      }
    }

    // Try 3: Search in all bundles
    if data == nil {
      for bundle in Bundle.allBundles {
        if let url = bundle.url(forResource: "Restaurants", withExtension: "json") {
          data = try? Data(contentsOf: url)
          if data != nil {
            logger.info("Loaded Restaurants.json from bundle: \(bundle.bundlePath)")
            break
          }
        }
      }
    }

    guard let jsonData = data else { return nil }

    do {
      let decoded = try JSONDecoder().decode(RestaurantsResponse.self, from: jsonData)
      logger.info("Parsed \(decoded.restaurants.count) restaurants from JSON.")
      return decoded
    } catch {
      logger.error("Failed to decode Restaurants.json: \(error.localizedDescription)")
      return nil
    }
  }

  /// Last-resort fallback for when `Restaurants.json` can't be found or parsed at all.
  /// Only inserts if the store is completely empty (any origin) — this guards against
  /// re-inserting this small fallback set on every launch once JSON loading is fixed but
  /// a user has since deleted everything.
  ///
  /// NOTE ON TAXONOMY: this set predates `Cuisine`/`CuisineMapper` and its `tags` still
  /// use a third, pre-taxonomy vocabulary (e.g. "tasting-menu", "upscale", "speakeasy").
  /// It deliberately does NOT set `cuisineRaw` on insert — `CuisineBackfillMigration`,
  /// which always runs immediately after seeding in `ChooseThereApp`, resolves every
  /// `cuisineRaw == nil` row via the same `CuisineMapper` used everywhere else, on the
  /// same launch. That resolver is universal across vocabularies by design (category →
  /// tags → name-token fallback → `.outros`), so an "incompatible vocabulary" here can
  /// never produce a raw/bilingual string reaching the UI — worst case is `.outros`,
  /// same as any other unresolvable row. This is why the fallback is kept rather than
  /// replaced with an explicit error state: the failure mode it originally guarded
  /// against (mismatched-vocabulary strings rendered as filter chips) is now structurally
  /// impossible, and losing the fallback would instead turn a rare bundle-resource
  /// packaging bug into a permanently empty app for the user it hits.
  private static func seedFromEmbeddedDataIfEmpty(context: ModelContext) {
    do {
      let existingCount = try context.fetchCount(FetchDescriptor<RestaurantModel>())
      guard existingCount == 0 else {
        logger.info("Embedded seed skipped: store already has \(existingCount) restaurant(s).")
        return
      }

      let embeddedRestaurants: [(id: String, name: String, category: String, address: String, tags: [String], lat: Double, lng: Double)] = [
        ("izakaya-matsu", "Izakaya Matsu", "bar", "Rua Pedroso de Morais, 403", ["bar", "izakaya", "japanese", "drinks"], -23.5648, -46.6933),
        ("aizome", "Aizomê", "restaurant", "Alameda Fernão Cardim, 70", ["japanese", "sushi", "fine-dining", "omakase"], -23.5704, -46.6502),
        ("la-pizza-della-nonna", "La Pizza della Nonna", "restaurant", "Rua Haddock Lobo, 1240", ["italian", "pizza", "casual"], -23.5549, -46.6636),
        ("mocoto", "Mocotó", "restaurant", "Av. Nossa Senhora do Loreto, 1100", ["brazilian", "nordestino", "comfort-food"], -23.4904, -46.5891),
        ("mani", "Maní", "restaurant", "Rua Joaquim Antunes, 210", ["brazilian", "contemporary", "fine-dining"], -23.5653, -46.6797),
        ("beco-do-batman", "Bar do Beco", "bar", "Rua Gonçalo Afonso, 87", ["bar", "drinks", "craft-beer", "casual"], -23.5555, -46.6862),
        ("jiquitaia", "Jiquitaia", "restaurant", "Rua Antonio Carlos, 268", ["brazilian", "contemporary", "tasting-menu"], -23.5525, -46.6675),
        ("tanit", "Tanit", "restaurant", "Rua General Mena Barreto, 765", ["mediterranean", "lebanese", "middle-eastern"], -23.5774, -46.6671),
        ("a-casa-do-porco", "A Casa do Porco", "restaurant", "Rua Araújo, 124", ["brazilian", "pork", "fine-dining", "meat"], -23.5416, -46.6455),
        ("astor", "Astor", "bar", "Rua Delfina, 163", ["bar", "cocktails", "drinks", "upscale"], -23.5555, -46.6857),
        ("ramen-kazu", "Ramen Kazu", "restaurant", "Rua Thomaz Gonzaga, 84", ["japanese", "ramen", "casual", "noodles"], -23.5556, -46.6395),
        ("tordesilhas", "Tordesilhas", "restaurant", "Alameda Tietê, 489", ["brazilian", "regional", "comfort-food"], -23.5539, -46.6678),
        ("meats", "Meats", "restaurant", "Rua Fradique Coutinho, 1460", ["american", "burger", "bbq", "meat"], -23.5611, -46.6913),
        ("tuju", "Tuju", "restaurant", "Rua Fradique Coutinho, 1248", ["brazilian", "fine-dining", "contemporary", "tasting-menu"], -23.5604, -46.6896),
        ("bar-da-dona-onca", "Bar da Dona Onça", "bar", "Av. Ipiranga, 200", ["bar", "brazilian", "boteco", "drinks"], -23.5453, -46.6438),
        ("sushi-leblon", "Sushi Leblon", "restaurant", "Rua Dias Ferreira, 256", ["japanese", "sushi", "upscale"], -23.5649, -46.6927),
        ("koya", "Koya", "restaurant", "Rua Wisard, 419", ["japanese", "ramen", "izakaya", "noodles"], -23.5574, -46.6870),
        ("pi-burger", "Pi Burger", "restaurant", "Rua Girassol, 381", ["american", "burger", "casual"], -23.5586, -46.6869),
        ("sal-gastronomia", "Sal Gastronomia", "restaurant", "Rua Minas Gerais, 352", ["brazilian", "contemporary", "upscale"], -23.5571, -46.6529),
        ("frank-bar", "Frank Bar", "bar", "Rua Aspicuelta, 599", ["bar", "cocktails", "speakeasy", "drinks"], -23.5582, -46.6879),
      ]

      for r in embeddedRestaurants {
        let model = RestaurantModel(
          id: r.id,
          name: r.name,
          category: r.category,
          address: r.address,
          city: "São Paulo",
          state: "SP",
          tags: r.tags,
          notes: "",
          externalLink: nil,
          lat: r.lat,
          lng: r.lng,
          origin: RestaurantOrigin.seed.rawValue
        )
        context.insert(model)
      }
      try context.save()
      logger.info("Embedded seed completed: \(embeddedRestaurants.count) restaurants inserted.")
    } catch {
      logger.error("Embedded seed failed: \(error.localizedDescription)")
    }
  }
}
