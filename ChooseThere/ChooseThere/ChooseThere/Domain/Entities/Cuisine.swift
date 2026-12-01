//
//  Cuisine.swift
//  ChooseThere
//
//  Canonical Portuguese-language cuisine taxonomy.
//

import SwiftUI

/// The single source of truth for "what kind of restaurant is this" across the whole
/// app — filter chips, free-text search, the roulette, learned preferences, and Apple
/// Maps queries. Before this type existed, that concept was spread across 9 raw
/// `category` strings and 45 free-form `tags` mixing Portuguese, English, and slugs.
///
/// `rawValue` is a stable ASCII slug: it is what gets persisted (SwiftData, backups,
/// `LearnedPreferences` weights) and must never change once shipped, even if
/// `displayName` wording changes later. `displayName` is the only thing users see.
nonisolated enum Cuisine: String, CaseIterable, Codable, Identifiable, Sendable {
  case brasileira
  case bar
  case japonesa
  case brunch
  case italiana
  case contemporanea
  case hamburguer
  case cafeteria
  case arabe
  case outros

  var id: String { rawValue }

  /// User-facing Portuguese label. Shown in chips, section headers, and cards.
  var displayName: String {
    switch self {
    case .brasileira: "Brasileira"
    case .bar: "Bar e Boteco"
    case .japonesa: "Japonesa e Asiática"
    case .brunch: "Brunch e Padaria"
    case .italiana: "Italiana"
    case .contemporanea: "Contemporânea"
    case .hamburguer: "Hambúrguer"
    case .cafeteria: "Cafeteria e Doces"
    case .arabe: "Árabe e Mediterrânea"
    case .outros: "Outros"
    }
  }

  /// Primary SF Symbol used on cards, chips, and generated artwork.
  var icon: String {
    switch self {
    case .brasileira: "leaf.fill"
    case .bar: "wineglass.fill"
    case .japonesa: "fish.fill"
    case .brunch: "sun.max.fill"
    case .italiana: "fork.knife"
    case .contemporanea: "star.fill"
    case .hamburguer: "takeoutbag.and.cup.and.straw.fill"
    case .cafeteria: "cup.and.saucer.fill"
    case .arabe: "moon.stars.fill"
    case .outros: "fork.knife.circle.fill"
    }
  }

  /// Secondary decorative SF Symbol used to compose generated artwork.
  var decorativeIcon: String {
    switch self {
    case .brasileira: "star.fill"
    case .bar: "sparkles"
    case .japonesa: "leaf.fill"
    case .brunch: "cup.and.saucer.fill"
    case .italiana: "leaf.fill"
    case .contemporanea: "sparkles"
    case .hamburguer: "star.fill"
    case .cafeteria: "heart.fill"
    case .arabe: "star.fill"
    case .outros: "sparkle"
    }
  }

  /// Primary color for gradients, placeholders, and generated artwork.
  @MainActor var primaryColor: Color {
    switch self {
    case .brasileira: Color(hex: 0x009739) // Verde Brasil
    case .bar: Color(hex: 0x9B59B6) // Roxo noturno
    case .japonesa: Color(hex: 0xE74C3C) // Vermelho tradicional
    case .brunch: Color(hex: 0xF39C12) // Laranja sol
    case .italiana: Color(hex: 0x27AE60) // Verde italiano
    case .contemporanea: Color(hex: 0x1A1A2E) // Azul escuro elegante
    case .hamburguer: Color(hex: 0xE67E22) // Laranja burger
    case .cafeteria: Color(hex: 0x8B4513) // Marrom café
    case .arabe: Color(hex: 0xD4AC0D) // Dourado árabe
    case .outros: AppColors.primary
    }
  }

  /// Secondary color for gradients.
  @MainActor var secondaryColor: Color {
    switch self {
    case .brasileira: Color(hex: 0xFEDF00) // Amarelo Brasil
    case .bar: Color(hex: 0x2C3E50) // Azul escuro
    case .japonesa: Color(hex: 0xFFB7C5) // Rosa sakura
    case .brunch: Color(hex: 0xFFE5B4) // Peach suave
    case .italiana: Color(hex: 0xE74C3C) // Vermelho tomate
    case .contemporanea: Color(hex: 0xD4AF37) // Dourado elegante
    case .hamburguer: Color(hex: 0xF39C12) // Amarelo mostarda
    case .cafeteria: Color(hex: 0xD2B48C) // Bege creme
    case .arabe: Color(hex: 0x7D3C98) // Roxo berinjela
    case .outros: AppColors.accent
    }
  }

  /// Stable sort order for chip rows and grouped sections — roughly seed frequency,
  /// with `outros` always last so it reads as a catch-all.
  var sortOrder: Int {
    switch self {
    case .brasileira: 0
    case .bar: 1
    case .japonesa: 2
    case .brunch: 3
    case .italiana: 4
    case .contemporanea: 5
    case .hamburguer: 6
    case .cafeteria: 7
    case .arabe: 8
    case .outros: 9
    }
  }

  /// English natural-language term for `MKLocalSearch.Request.naturalLanguageQuery`.
  /// MapKit search only understands English/natural-language terms, so this replaces
  /// the old Portuguese-keyed `AppleMapsNearbySearchService.categoryQueries` dictionary
  /// — which no app-produced category string could ever actually hit, since the app's
  /// own categories were always English/slug, never Portuguese.
  var appleMapsQuery: String {
    switch self {
    case .brasileira: "brazilian restaurant"
    case .bar: "bar"
    case .japonesa: "japanese restaurant"
    case .brunch: "brunch"
    case .italiana: "italian restaurant"
    case .contemporanea: "contemporary restaurant"
    case .hamburguer: "burger"
    case .cafeteria: "cafe"
    case .arabe: "middle eastern restaurant"
    case .outros: "restaurant"
    }
  }
}

extension Sequence where Element == Cuisine {
  /// Deduplicated, stably sorted list — the shape every chip row wants.
  func sortedUnique() -> [Cuisine] {
    Array(Set(self)).sorted { $0.sortOrder < $1.sortOrder }
  }
}
