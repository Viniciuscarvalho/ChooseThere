//
//  RestaurantListView.swift
//  ChooseThere
//
//  Created by Vinicius Carvalho Marques on 12/18/25.
//

import SwiftUI
import SwiftData

struct RestaurantListView: View {
  @Environment(AppRouter.self) private var router
  @Environment(\.modelContext) private var modelContext
  @Environment(\.openURL) private var openURL

  @State private var viewModel: RestaurantListViewModel?
  @State private var showCategoryFilter = false

  // MARK: - Editor Sheet

  @State private var editorMode: RestaurantEditorViewModel.Mode?

  // MARK: - Delete Confirmation

  @State private var restaurantPendingDelete: Restaurant?

  private var isShowingDeleteConfirmation: Binding<Bool> {
    Binding(
      get: { restaurantPendingDelete != nil },
      set: { if !$0 { restaurantPendingDelete = nil } }
    )
  }

  var body: some View {
    ZStack {
      AppColors.background.ignoresSafeArea()

      if let vm = viewModel {
        if vm.isLoading {
          ProgressView()
            .tint(AppColors.primary)
        } else if let error = vm.errorMessage {
          errorView(message: error)
        } else {
          contentView(vm: vm)
        }
      } else {
        ProgressView()
          .tint(AppColors.primary)
      }
    }
    .onAppear {
      initializeViewModel()
    }
    .sheet(item: $editorMode) { mode in
      RestaurantEditorView(
        mode: mode,
        restaurantRepository: SwiftDataRestaurantRepository(context: modelContext),
        onSaved: {
          viewModel?.reload()
        }
      )
    }
    .confirmationDialog(
      "Excluir \(restaurantPendingDelete?.name ?? "restaurante")?",
      isPresented: isShowingDeleteConfirmation,
      titleVisibility: .visible
    ) {
      Button("Excluir", role: .destructive) {
        if let restaurant = restaurantPendingDelete {
          viewModel?.deleteRestaurant(restaurant)
        }
        restaurantPendingDelete = nil
      }
      Button("Cancelar", role: .cancel) {
        restaurantPendingDelete = nil
      }
    } message: {
      Text("Esta ação não pode ser desfeita.")
    }
  }

  // MARK: - Content

  private func contentView(vm: RestaurantListViewModel) -> some View {
    VStack(spacing: 0) {
      // Header
      headerSection(vm: vm)

      // Search bar
      searchBar(vm: vm)

      // Category filter chips
      categoryFilter(vm: vm)

      // Restaurant list
      restaurantList(vm: vm)
    }
  }

  // MARK: - Header

  private func headerSection(vm: RestaurantListViewModel) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 8) {
        Text("Minha Base")
          .font(.title.weight(.bold))
          .foregroundStyle(AppColors.textPrimary)

        // Badge indicando que são restaurantes salvos
        HStack(spacing: 4) {
          Image(systemName: "checkmark.seal.fill")
            .font(.system(size: 10))
          Text("São Paulo")
            .font(.caption2.weight(.medium))
        }
        .foregroundStyle(AppColors.primary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(AppColors.primary.opacity(0.12), in: Capsule())

        Spacer()

        Button {
          editorMode = .create
        } label: {
          Image(systemName: "plus.circle.fill")
            .font(.system(size: 26))
            .foregroundStyle(AppColors.primary)
        }
        .accessibilityLabel("Adicionar restaurante")
        .accessibilityHint("Toque para cadastrar um novo restaurante em Minha Base")
      }

      Text("\(vm.filteredRestaurants.count) restaurantes salvos para explorar")
        .font(.subheadline)
        .foregroundStyle(AppColors.textSecondary)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 20)
    .padding(.top, 16)
    .padding(.bottom, 12)
  }

  // MARK: - Search Bar

  private func searchBar(vm: RestaurantListViewModel) -> some View {
    HStack(spacing: 12) {
      Image(systemName: "magnifyingglass")
        .font(.system(size: 18, weight: .medium))
        .foregroundStyle(AppColors.textSecondary)

      TextField("Buscar por nome ou categoria...", text: Binding(
        get: { vm.searchText },
        set: { vm.searchText = $0 }
      ))
      .font(.body)
      .foregroundStyle(AppColors.textPrimary)
      .autocorrectionDisabled()

      if !vm.searchText.isEmpty {
        Button {
          vm.searchText = ""
        } label: {
          Image(systemName: "xmark.circle.fill")
            .font(.system(size: 18))
            .foregroundStyle(AppColors.textSecondary)
        }
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .background(AppColors.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 14, style: .continuous)
        .stroke(AppColors.divider, lineWidth: 1)
    )
    .padding(.horizontal, 20)
    .padding(.bottom, 12)
  }

  // MARK: - Category Filter

  private func categoryFilter(vm: RestaurantListViewModel) -> some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        // "All" chip
        categoryChip(title: "Todos", isSelected: vm.selectedCuisine == nil) {
          vm.selectedCuisine = nil
        }

        ForEach(vm.availableCuisines) { cuisine in
          categoryChip(
            title: cuisine.displayName,
            isSelected: vm.selectedCuisine == cuisine
          ) {
            vm.selectedCuisine = vm.selectedCuisine == cuisine ? nil : cuisine
          }
        }
      }
      .padding(.horizontal, 20)
    }
    .padding(.bottom, 16)
  }

  private func categoryChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.subheadline.weight(.medium))
        .foregroundStyle(isSelected ? AppColors.textPrimary : AppColors.textSecondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(
          isSelected ? AppColors.primary : AppColors.surface,
          in: Capsule()
        )
        .overlay(
          Capsule()
            .stroke(isSelected ? AppColors.primary : AppColors.divider, lineWidth: 1)
        )
    }
    .buttonStyle(.plain)
  }

  // MARK: - Restaurant List

  private func restaurantList(vm: RestaurantListViewModel) -> some View {
    ScrollView {
      if vm.filteredRestaurants.isEmpty {
        emptyState(vm: vm)
      } else {
        LazyVStack(spacing: 16, pinnedViews: [.sectionHeaders]) {
          let grouped = vm.groupedByCuisine()

          ForEach(grouped, id: \.cuisine) { group in
            Section {
              ForEach(group.restaurants, id: \.id) { restaurant in
                restaurantCard(restaurant: restaurant, vm: vm)
              }
            } header: {
              sectionHeader(title: group.cuisine.displayName)
            }
          }
        }
        .padding(.horizontal, 20)
      }
    }
  }

  // MARK: - Empty State

  @ViewBuilder
  private func emptyState(vm: RestaurantListViewModel) -> some View {
    let isFiltering = !vm.searchText.isEmpty || vm.selectedCuisine != nil

    VStack(spacing: 16) {
      Image(systemName: isFiltering ? "magnifyingglass" : "fork.knife.circle")
        .font(.system(size: 44))
        .foregroundStyle(AppColors.textSecondary.opacity(0.5))

      Text(isFiltering ? "Nenhum restaurante encontrado" : "Sua base está vazia")
        .font(.headline)
        .foregroundStyle(AppColors.textPrimary)

      Text(
        isFiltering
          ? "Tente ajustar a busca ou remover o filtro de categoria."
          : "Adicione restaurantes manualmente para começar a montar sua lista."
      )
      .font(.subheadline)
      .foregroundStyle(AppColors.textSecondary)
      .multilineTextAlignment(.center)
      .padding(.horizontal, 32)

      if !isFiltering {
        Button {
          editorMode = .create
        } label: {
          Label("Adicionar restaurante", systemImage: "plus")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(AppColors.primary, in: Capsule())
        }
      }
    }
    .padding(.top, 60)
    .frame(maxWidth: .infinity)
  }

  // MARK: - Restaurant Card

  private func restaurantCard(restaurant: Restaurant, vm: RestaurantListViewModel) -> some View {
    let linkOpener = ExternalLinkOpener(openURL: openURL)

    return RestaurantCard(
      restaurant: restaurant,
      distance: nil, // Distância não disponível na lista "Minha base"
      onTap: {
        router.pushOverlay(.result(restaurantId: restaurant.id))
      },
      onQuickAction: { action in
        handleQuickAction(action, for: restaurant, linkOpener: linkOpener)
      },
      onEdit: {
        editorMode = .edit(restaurant)
      },
      onToggleFavorite: {
        vm.toggleFavorite(for: restaurant)
      },
      onDelete: {
        restaurantPendingDelete = restaurant
      }
    )
  }
  
  // MARK: - Quick Action Handler
  
  private func handleQuickAction(
    _ action: QuickAction,
    for restaurant: Restaurant,
    linkOpener: ExternalLinkOpener
  ) {
    switch action {
    case .tripAdvisor:
      if let url = restaurant.tripAdvisorURL {
        linkOpener.openTripAdvisor(url: url)
      }
    case .iFood:
      if let url = restaurant.iFoodURL {
        linkOpener.openIFood(url: url)
      }
    case .rideOrRoute:
      linkOpener.openRideOrRoute(
        ride99URL: restaurant.ride99URL,
        restaurantName: restaurant.name,
        latitude: restaurant.lat,
        longitude: restaurant.lng
      )
    case .searchTripAdvisor:
      linkOpener.searchTripAdvisor(
        restaurantName: restaurant.name,
        city: restaurant.city
      )
    case .searchIFood:
      linkOpener.searchIFood(
        restaurantName: restaurant.name,
        city: restaurant.city
      )
    }
  }

  // MARK: - Section Header

  private func sectionHeader(title: String) -> some View {
    HStack {
      Text(title)
        .font(.headline.weight(.semibold))
        .foregroundStyle(AppColors.textPrimary)

      Spacer()
    }
    .padding(.vertical, 8)
    .padding(.horizontal, 4)
    .background(AppColors.background)
  }

  // MARK: - Error View

  private func errorView(message: String) -> some View {
    VStack(spacing: 16) {
      Image(systemName: "exclamationmark.triangle.fill")
        .font(.largeTitle)
        .foregroundStyle(AppColors.error)

      Text(message)
        .font(.body)
        .foregroundStyle(AppColors.textSecondary)
        .multilineTextAlignment(.center)
    }
    .padding(20)
  }

  // MARK: - Helpers

  private func initializeViewModel() {
    guard viewModel == nil else { return }
    let repo = SwiftDataRestaurantRepository(context: modelContext)
    let vm = RestaurantListViewModel(restaurantRepository: repo)
    vm.loadRestaurants()
    viewModel = vm
  }
}

#Preview {
  RestaurantListView()
    .environment(AppRouter())
    .modelContainer(for: RestaurantModel.self, inMemory: true)
}

