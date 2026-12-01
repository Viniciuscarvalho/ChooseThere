//
//  PreferencesViewModel.swift
//  ChooseThere
//
//  Created by Vinicius Carvalho Marques on 12/18/25.
//

import Foundation
import Observation
import CoreLocation

@MainActor
@Observable
final class PreferencesViewModel {
  // MARK: - State

  /// Cuisines present in the current catalog, sorted for stable chip rendering. At most
  /// 10 values (the whole taxonomy), replacing the old 45-tag chip wall.
  private(set) var availableCuisines: [Cuisine] = []
  var selectedCuisines: Set<Cuisine> = []
  var avoidCuisines: Set<Cuisine> = []
  var selectedRadius: Int? = nil
  var selectedPriceTier: PriceTier? = nil
  var ratingPriority: RatingPriority = .none

  // Session state
  private(set) var drawnRestaurantIds: Set<String> = []
  private(set) var reRollCount: Int = 0
  let maxReRolls = 3

  var canReRoll: Bool { reRollCount < maxReRolls }

  // MARK: - Dependencies

  private let restaurantRepository: any RestaurantRepository
  private let smartRoulette: SmartRouletteProtocol

  init(
    restaurantRepository: any RestaurantRepository,
    visitRepository: (any VisitRepository)? = nil,
    smartRoulette: SmartRouletteProtocol? = nil
  ) {
    self.restaurantRepository = restaurantRepository
    
    // Criar SmartRouletteService se não fornecido
    if let provided = smartRoulette {
      self.smartRoulette = provided
    } else if let visitRepo = visitRepository {
      // Usar visitRepository fornecido para criar SmartRouletteService com anti-repetição
      let recentHistory = RecentHistoryService(visitRepository: visitRepo)
      self.smartRoulette = SmartRouletteService(recentHistoryProvider: recentHistory)
    } else {
      // Fallback: criar SmartRouletteService sem histórico (comportamento antigo)
      // Usa um mock RecentHistoryProvider que sempre retorna vazio
      let mockHistory = MockRecentHistoryProvider()
      self.smartRoulette = SmartRouletteService(recentHistoryProvider: mockHistory)
    }
  }

  // MARK: - Actions

  func loadCuisines() {
    do {
      let restaurants = try restaurantRepository.fetchAll()
      availableCuisines = restaurants.map(\.cuisine).sortedUnique()
    } catch {
      availableCuisines = []
    }
  }

  func toggleCuisine(_ cuisine: Cuisine) {
    if selectedCuisines.contains(cuisine) {
      selectedCuisines.remove(cuisine)
    } else {
      selectedCuisines.insert(cuisine)
    }
  }

  func toggleAvoidCuisine(_ cuisine: Cuisine) {
    if avoidCuisines.contains(cuisine) {
      avoidCuisines.remove(cuisine)
    } else {
      avoidCuisines.insert(cuisine)
    }
  }

  func buildContext(userLocation: CLLocationCoordinate2D? = nil) -> PreferenceContext {
    PreferenceContext(
      desiredCuisines: selectedCuisines,
      avoidCuisines: avoidCuisines,
      radiusKm: selectedRadius,
      priceTier: selectedPriceTier,
      userLocation: userLocation,
      ratingPriority: ratingPriority
    )
  }

  /// Returns a restaurant id, or nil if none found
  func draw(userLocation: CLLocationCoordinate2D? = nil) -> String? {
    do {
      var restaurants = try restaurantRepository.fetchAll()
      
      // Filtrar por cidade selecionada se não for "Any City"
      if let cityKey = AppSettingsStorage.selectedCityKey,
         let parsed = AppSettingsStorage.parseSelectedCity() {
        restaurants = restaurants.filter { restaurant in
          restaurant.city.lowercased() == parsed.city.lowercased() &&
          restaurant.state.lowercased() == parsed.state.lowercased()
        }
      }
      
      let context = buildContext(userLocation: userLocation)
      if let picked = smartRoulette.pick(
        from: restaurants,
        context: context,
        sessionExcludes: drawnRestaurantIds
      ) {
        drawnRestaurantIds.insert(picked.id)
        return picked.id
      }
      return nil
    } catch {
      return nil
    }
  }

  func reRoll(userLocation: CLLocationCoordinate2D? = nil) -> String? {
    guard canReRoll else { return nil }
    reRollCount += 1
    return draw(userLocation: userLocation)
  }

  func resetSession() {
    drawnRestaurantIds.removeAll()
    reRollCount = 0
  }
}

// MARK: - Mock RecentHistoryProvider

/// Mock que sempre retorna vazio (para compatibilidade quando VisitRepository não está disponível)
private final class MockRecentHistoryProvider: RecentHistoryProviding {
  func recentRestaurantIDs(limit: Int) throws -> [String] {
    return []
  }
}



