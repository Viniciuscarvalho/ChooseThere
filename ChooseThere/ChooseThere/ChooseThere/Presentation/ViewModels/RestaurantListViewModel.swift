//
//  RestaurantListViewModel.swift
//  ChooseThere
//
//  Created by Vinicius Carvalho Marques on 12/18/25.
//

import Combine
import Foundation
import Observation

@MainActor
@Observable
final class RestaurantListViewModel {
  // MARK: - Published State

  private(set) var restaurants: [Restaurant] = []
  private(set) var filteredRestaurants: [Restaurant] = []
  /// Cuisines present in the loaded restaurants, sorted for stable chip rendering. At
  /// most 10 values (the whole taxonomy).
  private(set) var availableCuisines: [Cuisine] = []
  private(set) var isLoading = false
  private(set) var errorMessage: String?

  var searchText: String = "" {
    didSet { applyFilters() }
  }

  var selectedCuisine: Cuisine? = nil {
    didSet { applyFilters() }
  }

  // MARK: - Dependencies

  private let restaurantRepository: RestaurantRepository
  private let appleMapsService: AppleMapsNearbySearchService
  private let cityGeocodingService: CityGeocodingService.Type

  // MARK: - Init

  init(
    restaurantRepository: RestaurantRepository,
    appleMapsService: AppleMapsNearbySearchService? = nil,
    cityGeocodingService: CityGeocodingService.Type = CityGeocodingService.self
  ) {
    self.restaurantRepository = restaurantRepository
    // Construído no corpo do init (não como valor default do parâmetro) para que a
    // chamada ao inicializador main-actor-isolated de AppleMapsNearbySearchService
    // ocorra dentro do contexto MainActor desta classe, evitando o aviso do compilador
    // sobre isolamento em um contexto síncrono não isolado.
    self.appleMapsService = appleMapsService ?? AppleMapsNearbySearchService()
    self.cityGeocodingService = cityGeocodingService
  }

  // MARK: - Public Methods

  func loadRestaurants() {
    isLoading = true
    errorMessage = nil

    Task {
      do {
        var allRestaurants = try restaurantRepository.fetchAll()
        
        // Filtrar por cidade selecionada se não for "Any City"
        if AppSettingsStorage.selectedCityKey != nil,
           let parsed = AppSettingsStorage.parseSelectedCity() {
          let cityFiltered = allRestaurants.filter { restaurant in
            restaurant.city.lowercased() == parsed.city.lowercased() &&
            restaurant.state.lowercased() == parsed.state.lowercased()
          }
          
          // Se não encontrou restaurantes locais para a cidade, buscar no Apple Maps
          if cityFiltered.isEmpty {
            await loadRestaurantsFromAppleMaps(city: parsed.city, state: parsed.state)
            return
          }
          
          allRestaurants = cityFiltered
        }
        
        await MainActor.run {
          restaurants = allRestaurants
          extractCuisines()
          applyFilters()
          isLoading = false
        }
      } catch {
        await MainActor.run {
          errorMessage = "Erro ao carregar restaurantes: \(error.localizedDescription)"
          isLoading = false
        }
      }
    }
  }
  
  /// Carrega restaurantes do Apple Maps quando a cidade não está no JSON local
  private func loadRestaurantsFromAppleMaps(city: String, state: String) async {
    // Obter coordenadas da cidade
    guard let cityCoordinate = await cityGeocodingService.getCoordinates(city: city, state: state) else {
      await MainActor.run {
        errorMessage = "Não foi possível encontrar a localização de \(city), \(state)"
        isLoading = false
      }
      return
    }
    
    // Buscar restaurantes próximos usando Apple Maps
    do {
      let places = try await appleMapsService.search(
        radiusKm: 10, // Raio maior para cidade
        category: nil as String?,
        userCoordinate: cityCoordinate,
        cityHint: city
      )
      
      // Converter NearbyPlace para Restaurant (apenas para exibição na lista)
      // Nota: Estes não serão persistidos no SwiftData
      let restaurantsFromPlaces = places.map { place in
        Restaurant(
          id: place.id,
          name: place.name,
          category: place.categoryHint ?? "Restaurante",
          address: place.address ?? "",
          city: city,
          state: state,
          tags: [],
          notes: "",
          externalLink: place.externalLink,
          lat: place.latitude,
          lng: place.longitude,
          isFavorite: false,
          applePlaceResolved: true,
          applePlaceResolvedAt: Date(),
          applePlaceName: place.name,
          applePlaceAddress: place.address,
          ratingAverage: 0,
          ratingCount: 0,
          ratingLastVisitedAt: nil,
          cuisine: place.cuisineHint ?? CuisineMapper.resolve(category: nil, tags: [], name: place.name),
          origin: .appleMaps
        )
      }

      await MainActor.run {
        restaurants = restaurantsFromPlaces
        extractCuisines()
        applyFilters()
        isLoading = false
      }
    } catch {
      await MainActor.run {
        errorMessage = "Erro ao buscar restaurantes em \(city): \(error.localizedDescription)"
        isLoading = false
      }
    }
  }

  func toggleFavorite(for restaurant: Restaurant) {
    do {
      let newFavoriteStatus = !restaurant.isFavorite
      try restaurantRepository.setFavorite(id: restaurant.id, isFavorite: newFavoriteStatus)
      // Refresh the list
      if let index = restaurants.firstIndex(where: { $0.id == restaurant.id }) {
        var updated = restaurant
        updated.isFavorite = newFavoriteStatus
        restaurants[index] = updated
      }
      applyFilters()
    } catch {
      errorMessage = "Erro ao atualizar favorito"
    }
  }

  // MARK: - CRUD

  /// Removes `restaurant` from the visible list. Seed-origin rows are archived, not
  /// hard-deleted — see `RestaurantRepository.delete(id:)` — so this always calls the
  /// same repository method regardless of origin and just reflects the result locally.
  func deleteRestaurant(_ restaurant: Restaurant) {
    do {
      try restaurantRepository.delete(id: restaurant.id)
      restaurants.removeAll { $0.id == restaurant.id }
      extractCuisines()
      applyFilters()
    } catch {
      errorMessage = "Erro ao excluir restaurante"
    }
  }

  /// Re-fetches everything from the repository — used after the create/edit sheet
  /// saves, since `RestaurantEditorViewModel` writes directly through the repository
  /// rather than duplicating create/update logic here.
  func reload() {
    loadRestaurants()
  }

  // MARK: - Private Methods

  private func extractCuisines() {
    availableCuisines = restaurants.map(\.cuisine).sortedUnique()
  }

  private func applyFilters() {
    var result = restaurants

    // Filter by search text — still free-text against name/category/tags. Also matches
    // the Portuguese cuisine display name so searching "japonesa" finds sushi places
    // even though the raw `category`/`tags` fields are still English/slug internally.
    if !searchText.isEmpty {
      let lowercased = searchText.lowercased()
      result = result.filter { restaurant in
        restaurant.name.lowercased().contains(lowercased) ||
        restaurant.category.lowercased().contains(lowercased) ||
        restaurant.tags.contains { $0.lowercased().contains(lowercased) } ||
        restaurant.cuisine.displayName.lowercased().contains(lowercased)
      }
    }

    // Filter by cuisine
    if let cuisine = selectedCuisine {
      result = result.filter { $0.cuisine == cuisine }
    }

    // Sort by name
    result.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

    filteredRestaurants = result
  }

  /// Retorna restaurantes agrupados por cuisine
  func groupedByCuisine() -> [(cuisine: Cuisine, restaurants: [Restaurant])] {
    let grouped = Dictionary(grouping: filteredRestaurants) { $0.cuisine }
    return grouped
      .map { (cuisine: $0.key, restaurants: $0.value) }
      .sorted { $0.cuisine.sortOrder < $1.cuisine.sortOrder }
  }
}

