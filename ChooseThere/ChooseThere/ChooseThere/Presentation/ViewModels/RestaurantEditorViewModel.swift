//
//  RestaurantEditorViewModel.swift
//  ChooseThere
//
//  Backs the single create/edit Form sheet (RestaurantEditorView). No photo field —
//  user photo upload was explicitly out of scope; imagery comes only from generated
//  artwork and Apple Look Around (see CuisineArtworkView / LookAroundSnapshotService).
//

import Foundation
import Observation

@MainActor
@Observable
final class RestaurantEditorViewModel {
  /// Whether the sheet is creating a brand-new restaurant or editing an existing one.
  enum Mode: Identifiable {
    case create
    case edit(Restaurant)

    /// Lets `RestaurantListView` drive the sheet with `.sheet(item:)` — a stable id per
    /// restaurant for edit mode, and a single fixed id for create mode.
    var id: String {
      switch self {
      case .create: "create"
      case .edit(let restaurant): "edit-\(restaurant.id)"
      }
    }
  }

  // MARK: - Form Fields

  var name: String = ""
  var cuisine: Cuisine = .outros
  var address: String = ""
  var city: String = ""
  var state: String = ""
  var signatureDish: String = ""
  var notes: String = ""
  /// Comma-separated in the UI; parsed into `Restaurant.tags` on save.
  var tagsText: String = ""

  private(set) var errorMessage: String?

  // MARK: - Dependencies

  let mode: Mode
  private let restaurantRepository: RestaurantRepository

  var isEditing: Bool {
    if case .edit = mode { return true }
    return false
  }

  var navigationTitle: String {
    isEditing ? "Editar restaurante" : "Novo restaurante"
  }

  var canSave: Bool {
    !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  // MARK: - Init

  init(mode: Mode, restaurantRepository: RestaurantRepository) {
    self.mode = mode
    self.restaurantRepository = restaurantRepository

    switch mode {
    case .create:
      // Pré-preencher com a cidade atualmente selecionada, se houver — a maioria dos
      // restaurantes adicionados manualmente será da mesma cidade que o usuário já filtrou.
      if let parsed = AppSettingsStorage.parseSelectedCity() {
        city = parsed.city
        state = parsed.state
      }
    case .edit(let restaurant):
      name = restaurant.name
      cuisine = restaurant.cuisine
      address = restaurant.address
      city = restaurant.city
      state = restaurant.state
      signatureDish = restaurant.signatureDish ?? ""
      notes = restaurant.notes
      tagsText = restaurant.tags.joined(separator: ", ")
    }
  }

  // MARK: - Save

  /// Creates or updates the restaurant. Returns `true` on success — the caller (the
  /// list view) is responsible for dismissing the sheet and reloading.
  @discardableResult
  func save() -> Bool {
    let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedName.isEmpty else {
      errorMessage = "Informe um nome para o restaurante."
      return false
    }

    let trimmedAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
    let trimmedCity = city.trimmingCharacters(in: .whitespacesAndNewlines)
    let trimmedState = state.trimmingCharacters(in: .whitespacesAndNewlines)
    let trimmedSignatureDish = signatureDish.trimmingCharacters(in: .whitespacesAndNewlines)
    let parsedTags = tagsText
      .split(separator: ",")
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }

    do {
      switch mode {
      case .create:
        // lat/lng default to 0 and applePlaceResolved stays false — the existing
        // enrichment pipeline (RestaurantLocationEnrichmentService, triggered from
        // ResultView or the "Atualizar Localizações" batch tool) resolves real
        // coordinates from name+address+city+state, exactly as it already does for
        // seeded rows. No need to duplicate that geocoding here.
        let restaurant = Restaurant(
          id: Restaurant.makeUserID(),
          name: trimmedName,
          category: cuisine.rawValue,
          address: trimmedAddress,
          city: trimmedCity,
          state: trimmedState,
          tags: parsedTags,
          notes: notes,
          lat: 0,
          lng: 0,
          cuisine: cuisine,
          origin: .user,
          signatureDish: trimmedSignatureDish.isEmpty ? nil : trimmedSignatureDish
        )
        try restaurantRepository.create(restaurant)

      case .edit(let existing):
        var updated = existing
        updated.name = trimmedName
        updated.cuisine = cuisine
        updated.category = cuisine.rawValue
        updated.address = trimmedAddress
        updated.city = trimmedCity
        updated.state = trimmedState
        updated.tags = parsedTags
        updated.notes = notes
        updated.signatureDish = trimmedSignatureDish.isEmpty ? nil : trimmedSignatureDish
        try restaurantRepository.update(updated)
      }
      return true
    } catch {
      errorMessage = "Erro ao salvar restaurante: \(error.localizedDescription)"
      return false
    }
  }
}
