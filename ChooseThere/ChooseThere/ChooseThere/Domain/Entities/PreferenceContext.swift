//
//  PreferenceContext.swift
//  ChooseThere
//
//  Created by Vinicius Carvalho Marques on 12/18/25.
//

import Foundation
import CoreLocation

/// Modo de priorização por rating
enum RatingPriority: Int, CaseIterable, Identifiable {
  case none = 0      // Sem priorização
  case prefer = 1    // Preferir bem avaliados (maior probabilidade)
  case only = 2      // Apenas bem avaliados (filtro mínimo de 4.0)
  
  var id: Int { rawValue }
  
  var label: String {
    switch self {
    case .none: return "Todos"
    case .prefer: return "Preferir avaliados"
    case .only: return "Só top ★4+"
    }
  }
}

/// Captures user preferences for a single draw session
struct PreferenceContext {
  /// Cuisines the user wants (at least one match required, if non-empty). Replaces the
  /// old free-form `Set<String>` of tags — matching is now against `Restaurant.cuisine`
  /// everywhere, not raw tag strings, which fixes a real bug: the previous
  /// tag-only matcher never consulted `category` at all.
  var desiredCuisines: Set<Cuisine>
  /// Cuisines the user wants to avoid (no match allowed, if non-empty).
  var avoidCuisines: Set<Cuisine>
  var radiusKm: Int?
  var priceTier: PriceTier?
  var userLocation: CLLocationCoordinate2D?
  var ratingPriority: RatingPriority
  var learnedPreferences: LearnedPreferences?

  init(
    desiredCuisines: Set<Cuisine> = [],
    avoidCuisines: Set<Cuisine> = [],
    radiusKm: Int? = nil,
    priceTier: PriceTier? = nil,
    userLocation: CLLocationCoordinate2D? = nil,
    ratingPriority: RatingPriority = .none,
    learnedPreferences: LearnedPreferences? = nil
  ) {
    self.desiredCuisines = desiredCuisines
    self.avoidCuisines = avoidCuisines
    self.radiusKm = radiusKm
    self.priceTier = priceTier
    self.userLocation = userLocation
    self.ratingPriority = ratingPriority
    self.learnedPreferences = learnedPreferences
  }
}

enum PriceTier: Int, CaseIterable, Identifiable {
  case cheap = 1
  case moderate = 2
  case expensive = 3

  var id: Int { rawValue }

  var symbol: String {
    switch self {
    case .cheap: return "$"
    case .moderate: return "$$"
    case .expensive: return "$$$"
    }
  }
}

