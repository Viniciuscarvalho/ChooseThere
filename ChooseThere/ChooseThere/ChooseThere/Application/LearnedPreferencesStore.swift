//
//  LearnedPreferencesStore.swift
//  ChooseThere
//
//  Created by Vinicius Carvalho Marques on 12/29/25.
//

import Foundation

// MARK: - LearnedPreferencesStoring Protocol

/// Protocolo para persistência de preferências aprendidas
protocol LearnedPreferencesStoring {
  /// Carrega as preferências aprendidas
  func load() -> LearnedPreferences

  /// Salva as preferências aprendidas
  func save(_ prefs: LearnedPreferences)

  /// Reseta as preferências para o estado inicial
  func reset()
}

// MARK: - LearnedPreferencesStore

/// Store que persiste preferências aprendidas em UserDefaults
/// Usa JSON encode/decode para inspeção e debug fácil
final class LearnedPreferencesStore: LearnedPreferencesStoring {
  // MARK: - Constants

  private let userDefaultsKey = "learnedPreferences"

  // MARK: - Dependencies

  private let userDefaults: UserDefaults

  // MARK: - Initialization

  init(userDefaults: UserDefaults = .standard) {
    self.userDefaults = userDefaults
  }

  // MARK: - LearnedPreferencesStoring

  /// Carrega as preferências aprendidas do UserDefaults
  /// Retorna preferências vazias se não existir ou houver erro de decode
  func load() -> LearnedPreferences {
    guard let data = userDefaults.data(forKey: userDefaultsKey) else {
      return LearnedPreferences.empty()
    }

    do {
      let prefs = try JSONDecoder().decode(LearnedPreferences.self, from: data)

      // Verificar se precisa de migração
      if prefs.version < LearnedPreferences.currentVersion {
        return migrate(prefs)
      }

      return prefs
    } catch {
      print("⚠️ LearnedPreferencesStore: Failed to decode preferences: \(error)")
      return LearnedPreferences.empty()
    }
  }

  /// Salva as preferências aprendidas no UserDefaults
  func save(_ prefs: LearnedPreferences) {
    do {
      let data = try JSONEncoder().encode(prefs)
      userDefaults.set(data, forKey: userDefaultsKey)
    } catch {
      print("⚠️ LearnedPreferencesStore: Failed to encode preferences: \(error)")
    }
  }

  /// Reseta as preferências para o estado inicial (vazio)
  func reset() {
    userDefaults.removeObject(forKey: userDefaultsKey)
  }

  // MARK: - Migration

  /// Migra preferências de versões anteriores para a versão atual.
  private func migrate(_ prefs: LearnedPreferences) -> LearnedPreferences {
    var migrated = prefs

    if prefs.version < 2 {
      migrated = Self.migrateCategoryWeightsToCuisineSlugs(migrated)
    }

    // Salvar após migração
    save(migrated)

    return migrated
  }

  /// v1 → v2: `categoryWeights` was keyed by raw `category` strings (whatever a
  /// restaurant's `category` field or an Apple Maps display label happened to be —
  /// English, Portuguese, or a slug). v2 keys it by `Cuisine.rawValue` instead, so it
  /// lines up with how `RestaurantRandomizer` and `RatingViewModel` look weights up
  /// post-migration (`restaurant.cuisine.rawValue`).
  ///
  /// Multiple old keys can resolve to the same cuisine (e.g. stray Apple Maps display
  /// labels like "Restaurante"/"Café" that never matched any of the 9 official
  /// categories all fall through to `.outros`) — those are **averaged**, not summed,
  /// so the merged weight stays within `LearnedPreferences`' ±5 clamp instead of
  /// silently exceeding it. `tagWeights` is left untouched: tags were never
  /// category-shaped and still key additively via `matchScore`.
  static func migrateCategoryWeightsToCuisineSlugs(_ prefs: LearnedPreferences) -> LearnedPreferences {
    var grouped: [String: [Double]] = [:]
    for (categoryKey, weight) in prefs.categoryWeights {
      let cuisine = CuisineMapper.resolve(category: categoryKey, tags: [], name: "")
      grouped[cuisine.rawValue, default: []].append(weight)
    }

    var migratedCategoryWeights: [String: Double] = [:]
    for (cuisineRaw, weights) in grouped {
      let average = weights.reduce(0, +) / Double(weights.count)
      migratedCategoryWeights[cuisineRaw] = LearnedPreferences.clampWeight(average)
    }

    return LearnedPreferences(
      version: 2,
      tagWeights: prefs.tagWeights,
      categoryWeights: migratedCategoryWeights,
      updatedAt: prefs.updatedAt
    )
  }
}

// MARK: - Convenience Extensions

extension LearnedPreferencesStore {
  /// Atualiza os pesos com base em uma avaliação
  /// Conveniência que carrega, aplica e salva em uma operação
  func applyRating(
    rating: Int,
    tags: [String],
    category: String
  ) {
    var prefs = load()
    let delta = LearnedPreferences.weightDelta(forRating: rating)

    // Atualizar pesos das tags
    for tag in tags {
      prefs.updateWeight(forTag: tag, delta: delta)
    }

    // Atualizar peso da categoria
    prefs.updateWeight(forCategory: category, delta: delta)

    save(prefs)
  }

  /// Obtém o peso de sorteio para um restaurante
  func getSortingWeight(tags: [String], category: String) -> Double {
    let prefs = load()
    return prefs.sortingWeight(tags: tags, category: category)
  }
}

