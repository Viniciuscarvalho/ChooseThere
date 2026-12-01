//
//  RestaurantEditorView.swift
//  ChooseThere
//
//  One Form sheet serving both create and edit — the CRUD surface for "Minha Base".
//  Deliberately has no photo field: user photo upload was explicitly out of scope
//  (see CuisineArtworkView / RestaurantImageView for the backend-free imagery story).
//

import SwiftUI

struct RestaurantEditorView: View {
  @Environment(\.dismiss) private var dismiss

  @State private var viewModel: RestaurantEditorViewModel
  @State private var showingErrorAlert = false

  /// Called after a successful save so the presenting list can reload.
  let onSaved: () -> Void

  init(
    mode: RestaurantEditorViewModel.Mode,
    restaurantRepository: RestaurantRepository,
    onSaved: @escaping () -> Void
  ) {
    _viewModel = State(
      initialValue: RestaurantEditorViewModel(mode: mode, restaurantRepository: restaurantRepository)
    )
    self.onSaved = onSaved
  }

  var body: some View {
    NavigationStack {
      Form {
        Section("Informações") {
          TextField("Nome do restaurante", text: $viewModel.name)
            .autocorrectionDisabled(false)

          Picker("Categoria", selection: $viewModel.cuisine) {
            ForEach(Cuisine.allCases.sorted(by: { $0.sortOrder < $1.sortOrder })) { cuisine in
              Label(cuisine.displayName, systemImage: cuisine.icon)
                .tag(cuisine)
            }
          }
        }

        Section("Localização") {
          TextField("Endereço", text: $viewModel.address)
          TextField("Cidade", text: $viewModel.city)
          TextField("Estado (UF)", text: $viewModel.state)
            .textInputAutocapitalization(.characters)
        }

        Section {
          TextField("Ex: Moqueca de banana-da-terra", text: $viewModel.signatureDish)
          TextField("Tags (separadas por vírgula)", text: $viewModel.tagsText)
          TextField("Notas", text: $viewModel.notes, axis: .vertical)
            .lineLimit(3...6)
        } header: {
          Text("Detalhes")
        } footer: {
          Text("O prato sugerido aparece no card e ajuda a transmitir como é a comida, mesmo sem foto.")
        }
      }
      .navigationTitle(viewModel.navigationTitle)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancelar") {
            dismiss()
          }
          .foregroundStyle(AppColors.textSecondary)
        }

        ToolbarItem(placement: .confirmationAction) {
          Button("Salvar") {
            if viewModel.save() {
              onSaved()
              dismiss()
            } else {
              showingErrorAlert = true
            }
          }
          .disabled(!viewModel.canSave)
          .fontWeight(.semibold)
        }
      }
      .alert("Não foi possível salvar", isPresented: $showingErrorAlert) {
        Button("OK", role: .cancel) { }
      } message: {
        Text(viewModel.errorMessage ?? "Erro desconhecido.")
      }
    }
  }
}

// MARK: - Preview

#Preview("Criar") {
  RestaurantEditorView(
    mode: .create,
    restaurantRepository: PreviewRestaurantRepository(),
    onSaved: {}
  )
}

#Preview("Editar") {
  RestaurantEditorView(
    mode: .edit(
      Restaurant(
        id: "user-1",
        name: "Izakaya Matsu",
        category: Cuisine.japonesa.rawValue,
        address: "Rua Augusta, 123",
        city: "São Paulo",
        state: "SP",
        tags: ["sushi"],
        notes: "",
        lat: -23.5632,
        lng: -46.6541,
        cuisine: .japonesa,
        origin: .user,
        signatureDish: "Combinado de sashimi"
      )
    ),
    restaurantRepository: PreviewRestaurantRepository(),
    onSaved: {}
  )
}

/// Minimal no-op repository so `#Preview` doesn't need a live SwiftData container.
private final class PreviewRestaurantRepository: RestaurantRepository {
  func fetchAll() throws -> [Restaurant] { [] }
  func fetch(id: String) throws -> Restaurant? { nil }
  func setFavorite(id: String, isFavorite: Bool) throws {}
  func updateApplePlaceData(id: String, lat: Double, lng: Double, applePlaceName: String?, applePlaceAddress: String?) throws {}
  func markApplePlaceUnresolved(id: String) throws {}
  func updateRatingSnapshot(id: String, average: Double, count: Int, lastVisitedAt: Date?) throws {}
  func fetchUnresolvedLocations() throws -> [Restaurant] { [] }
  func updateExternalLinks(id: String, tripAdvisorURL: URL?, iFoodURL: URL?, ride99URL: URL?, imageURL: URL?) throws {}
  func updateExternalLink(id: String, externalLink: URL?) throws {}
  func create(_ restaurant: Restaurant) throws {}
  func update(_ restaurant: Restaurant) throws {}
  func delete(id: String) throws {}
  func archive(id: String) throws {}
  func updateImage(id: String, localFilename: String?, source: String?) throws {}
}
