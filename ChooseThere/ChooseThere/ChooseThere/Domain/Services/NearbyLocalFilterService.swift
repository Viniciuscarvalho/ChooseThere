//
//  NearbyLocalFilterService.swift
//  ChooseThere
//
//  Created by Vinicius Carvalho Marques on 12/26/25.
//

import CoreLocation
import Foundation

// MARK: - NearbyLocalFilterService

/// Serviço que filtra restaurantes locais por distância e categoria
/// Utiliza a fórmula de haversine do CoreLocation para cálculo de distância
struct NearbyLocalFilterService {
  /// Filtra restaurantes por distância e cuisine
  /// - Parameters:
  ///   - restaurants: Lista de restaurantes para filtrar
  ///   - userCoordinate: Coordenada atual do usuário
  ///   - radiusKm: Raio em quilômetros (1-10)
  ///   - cuisine: Cuisine opcional para filtrar (substitui o antigo filtro por string
  ///     de categoria/tag diacritic-folded — agora é uma comparação exata de enum)
  /// - Returns: Lista de restaurantes dentro do raio, ordenados por distância
  func filter(
    restaurants: [Restaurant],
    userCoordinate: CLLocationCoordinate2D,
    radiusKm: Int,
    cuisine: Cuisine? = nil
  ) -> [Restaurant] {
    let radiusMeters = Double(radiusKm) * 1000.0
    let userLocation = CLLocation(
      latitude: userCoordinate.latitude,
      longitude: userCoordinate.longitude
    )

    // Filtrar por distância
    var filtered = restaurants.filter { restaurant in
      let restaurantLocation = CLLocation(
        latitude: restaurant.lat,
        longitude: restaurant.lng
      )
      let distance = userLocation.distance(from: restaurantLocation)
      return distance <= radiusMeters
    }

    // Filtrar por cuisine se especificada
    if let cuisine {
      filtered = filtered.filter { $0.cuisine == cuisine }
    }

    // Preencher a distância, usada pela exibição e pelo agrupamento por faixa
    let measured = filtered.map { restaurant in
      var measuredRestaurant = restaurant
      measuredRestaurant.distanceKm = distance(to: restaurant, from: userCoordinate) / 1000.0
      return measuredRestaurant
    }

    // Ordenar por distância (mais próximo primeiro)
    return measured.sorted { ($0.distanceKm ?? .infinity) < ($1.distanceKm ?? .infinity) }
  }

  /// Calcula a distância em metros entre o usuário e um restaurante
  /// - Parameters:
  ///   - restaurant: Restaurante de destino
  ///   - userCoordinate: Coordenada do usuário
  /// - Returns: Distância em metros
  func distance(
    to restaurant: Restaurant,
    from userCoordinate: CLLocationCoordinate2D
  ) -> Double {
    let userLocation = CLLocation(
      latitude: userCoordinate.latitude,
      longitude: userCoordinate.longitude
    )
    let restaurantLocation = CLLocation(
      latitude: restaurant.lat,
      longitude: restaurant.lng
    )
    return userLocation.distance(from: restaurantLocation)
  }

  /// Formata a distância para exibição
  /// - Parameter meters: Distância em metros
  /// - Returns: String formatada (ex: "500 m", "1.2 km")
  static func formatDistance(_ meters: Double) -> String {
    if meters < 1000 {
      return String(format: "%.0f m", meters)
    } else {
      return String(format: "%.1f km", meters / 1000)
    }
  }
}

