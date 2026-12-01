//
//  PreferencesView.swift
//  ChooseThere
//
//  Created by Vinicius Carvalho Marques on 12/18/25.
//

import SwiftUI
import SwiftData

struct PreferencesView: View {
  @Environment(AppRouter.self) private var router
  @Environment(\.modelContext) private var modelContext
  @Environment(\.openURL) private var openURL
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @State private var viewModel: PreferencesViewModel?
  @State private var nearbyViewModel: NearbyModeViewModel?
  @State private var locationManager = LocationManager()
  @State private var showNoResultsAlert = false
  @State private var enrichmentManager = LocationEnrichmentManager()
  @State private var lookAroundManager = LookAroundBatchManager()
  @State private var showToolsSection = false
  @State private var showingSettings = false
  @State private var searchMode: SearchMode = AppSettingsStorage.searchMode

  private let radiusOptions: [Int?] = [nil, 1, 3, 5, 10]
  private let priceTierOptions: [PriceTier?] = [nil] + PriceTier.allCases

  var body: some View {
    ZStack {
      AppColors.background.ignoresSafeArea()

      if let vm = viewModel {
        VStack(spacing: 0) {
          ScrollView {
            VStack(alignment: .leading, spacing: 24) {
              headerSection

              // Segmento Minha Lista | Perto de mim
              searchModeSegment

              // Conteúdo baseado no modo selecionado
              if searchMode == .myList {
                myListContent(vm: vm)
              } else {
                nearbyContent
              }
            }
            .padding(20)
          }

          // Botão de sortear fixo acima da TabBar
          if searchMode == .myList && hasSelection(vm: vm) {
            sortButton(vm: vm)
              .transition(.move(edge: .bottom).combined(with: .opacity))
          } else if searchMode == .nearby {
            nearbyActionButton
              .transition(.move(edge: .bottom).combined(with: .opacity))
          }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: hasSelection(vm: vm))
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: searchMode)
      } else {
        ProgressView()
          .tint(AppColors.primary)
      }
    }
    .onAppear {
      initializeViewModel()
    }
    .sheet(isPresented: $showingSettings) {
      SettingsView()
    }
  }

  // MARK: - Header & Mode Segment (extracted to subviews)

  private var headerSection: some View {
    PreferencesHeaderView(onSettingsTapped: { showingSettings = true })
  }

  private var searchModeSegment: some View {
    ModeSelectionCardView(selectedMode: $searchMode)
  }

  // MARK: - My List Content

  @ViewBuilder
  private func myListContent(vm: PreferencesViewModel) -> some View {
    desiredTagsSection(vm: vm)
    radiusSection(vm: vm)
    priceTierSection(vm: vm)
    ratingPrioritySection(vm: vm)
    avoidTagsSection(vm: vm)
    toolsSection
    Spacer(minLength: 20)
  }

  // MARK: - Nearby Content

  @ViewBuilder
  private var nearbyContent: some View {
    if let nearbyVM = nearbyViewModel {
      VStack(spacing: 24) {
        // Info sobre cidade selecionada
        cityInfoCard

        // Filtros do Perto de mim
        nearbyFiltersSection(nearbyVM: nearbyVM)

        // Estado da busca
        nearbyStateView(nearbyVM: nearbyVM)

        Spacer(minLength: 20)
      }
      .onAppear {
        // Auto-search ao entrar na tela
        Task {
          await nearbyVM.performInitialSearchIfNeeded()
        }
      }
    } else {
      ProgressView()
        .tint(AppColors.primary)
    }
  }

  private var cityInfoCard: some View {
    CityInfoCard(
      cityDisplayName: currentCityDisplayName,
      onChangeTapped: { showingSettings = true }
    )
  }

  private func nearbyFiltersSection(nearbyVM: NearbyModeViewModel) -> some View {
    VStack(spacing: 16) {
      // Card: Fonte de dados (exibir apenas se a base local estiver disponível - SP)
      if nearbyVM.isLocalBaseAvailable {
        VStack(alignment: .leading, spacing: 12) {
          Text("Fonte de dados")
            .font(.headline)
            .foregroundStyle(AppColors.textPrimary)
            .accessibilityAddTraits(.isHeader)

          HStack(spacing: 8) {
            ForEach(NearbySource.allCases) { source in
              let isSelected = nearbyVM.source == source
              Button {
                nearbyVM.source = source
              } label: {
                HStack(spacing: 6) {
                  Image(systemName: source == .localBase ? "externaldrive.fill" : "map.fill")
                    .font(.system(size: 14))
                  Text(source.displayName)
                    .font(.subheadline.weight(.medium))
                }
                .foregroundStyle(isSelected ? AppColors.textPrimary : AppColors.textSecondary)
                .padding(.horizontal, 14)
                .frame(minHeight: 44) // Touch target mínimo HIG
                .background(
                  isSelected ? AppColors.primary : AppColors.surface,
                  in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .overlay(
                  RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(isSelected ? AppColors.primary : AppColors.divider, lineWidth: 1)
                )
              }
              .buttonStyle(.plain)
              .accessibilityLabel(source.displayName)
              .accessibilityHint(sourceAccessibilityHint(for: source))
              .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
          }
          .accessibilityElement(children: .contain)
          .accessibilityLabel("Selecionar fonte de dados")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColors.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: AppColors.divider.opacity(0.3), radius: 2, y: 1)
      }

      // Card: Raio de busca
      RadiusSelectorView(selectedRadius: Binding(
        get: { nearbyVM.radiusKm },
        set: { nearbyVM.radiusKm = $0 }
      ))
    }
  }

  private func sourceAccessibilityHint(for source: NearbySource) -> String {
    switch source {
    case .localBase:
      return "Busca em restaurantes salvos localmente"
    case .appleMaps:
      return "Busca lugares no Apple Maps"
    }
  }

  @ViewBuilder
  private func nearbyStateView(nearbyVM: NearbyModeViewModel) -> some View {
    switch nearbyVM.searchState {
    case .idle:
      nearbyIdleView

    case .loading:
      nearbyLoadingView

    case .noPermission:
      nearbyNoPermissionView(nearbyVM: nearbyVM)

    case .noResults:
      nearbyNoResultsView

    case .error(let message):
      nearbyErrorView(message: message)

    case .localResults(let restaurants):
      nearbyResultsView(restaurants: restaurants, nearbyVM: nearbyVM)

    case .appleMapsResults(let places):
      appleMapsResultsView(places: places, nearbyVM: nearbyVM)
    }
  }

  private var nearbyIdleView: some View {
    StateView.idle(
      title: "Busca por proximidade",
      message: "Toque em \"Buscar\" para encontrar restaurantes próximos usando sua localização atual."
    )
  }

  private var nearbyLoadingView: some View {
    VStack(alignment: .leading, spacing: 16) {
      // Mensagem de loading
      HStack(spacing: 8) {
        ProgressView()
          .scaleEffect(0.8)
          .tint(AppColors.primary)

        Text(nearbyViewModel?.source == .appleMaps
          ? "Buscando no Apple Maps..."
          : "Buscando restaurantes próximos...")
          .font(.subheadline)
          .foregroundStyle(AppColors.textSecondary)
      }
      .padding(.horizontal, 16)

      // Skeleton cards para feedback visual
      NearbySkeletonList(count: 5)
    }
    .accessibilityLabel("Carregando restaurantes próximos")
  }

  private func nearbyNoPermissionView(nearbyVM: NearbyModeViewModel) -> some View {
    StateView.noPermission(
      title: "Localização necessária",
      message: "Para encontrar restaurantes próximos, precisamos de acesso à sua localização.",
      canRequest: nearbyVM.canRequestPermission,
      requestAction: {
        Task { @MainActor in
          nearbyVM.requestLocationPermission()
          // Pequeno delay para o sistema processar
          try? await Task.sleep(for: .milliseconds(100))
          // Tentar buscar novamente após solicitar permissão
          await nearbyVM.searchNearby()
        }
      },
      openSettingsAction: { nearbyVM.openSettings() }
    )
  }

  private var nearbyNoResultsView: some View {
    StateView.empty(
      title: "Nenhum restaurante encontrado",
      message: nearbyNoResultsMessage,
      primaryAction: nearbyViewModel?.source == .appleMaps
        ? .init(title: "Tentar Minha base", style: .secondary, action: switchToLocalBase)
        : nil
    )
  }

  private var nearbyNoResultsMessage: String {
    if nearbyViewModel?.source == .appleMaps {
      return "Não encontramos lugares próximos no Apple Maps. Tente aumentar o raio, mudar os filtros ou usar \"Minha base\"."
    }
    return "Tente aumentar o raio de busca ou mudar os filtros."
  }

  private func nearbyErrorView(message: String) -> some View {
    // Detectar se é erro de rede para mostrar fallback
    let isNetworkError = message.lowercased().contains("conexão") ||
                         message.lowercased().contains("rede") ||
                         message.lowercased().contains("internet")

    if isNetworkError && nearbyViewModel?.source == .appleMaps {
      return AnyView(
        StateView.networkError(
          retryAction: {
            Task {
              await nearbyViewModel?.searchNearby()
            }
          },
          switchToLocalAction: switchToLocalBase
        )
      )
    }

    return AnyView(
      StateView.error(
        title: "Ops! Algo deu errado",
        message: message,
        retryAction: .init(title: "Tentar novamente", style: .primary) {
          Task {
            await nearbyViewModel?.searchNearby()
          }
        },
        fallbackAction: nearbyViewModel?.source == .appleMaps
          ? .init(title: "Usar Minha base", style: .secondary, action: switchToLocalBase)
          : nil
      )
    )
  }

  /// Muda para fonte "Minha base" como fallback
  private func switchToLocalBase() {
    nearbyViewModel?.source = .localBase
    Task {
      await nearbyViewModel?.searchNearby()
    }
  }

  private func nearbyResultsView(restaurants: [Restaurant], nearbyVM: NearbyModeViewModel) -> some View {
    let linkOpener = ExternalLinkOpener(openURL: openURL)

    return VStack(alignment: .leading, spacing: 12) {
      // Header com contagem e botão de atualizar com spinner
      HStack {
        HStack(spacing: 6) {
          Image(systemName: "externaldrive.fill")
            .font(.system(size: 14))
            .foregroundStyle(AppColors.primary)

          Text("\(restaurants.count) restaurantes encontrados")
            .font(.headline)
            .foregroundStyle(AppColors.textPrimary)
        }

        Spacer()

        Button {
          Task {
            await nearbyVM.refreshSearch()
          }
        } label: {
          Group {
            if nearbyVM.isRefreshing {
              ProgressView()
                .scaleEffect(0.8)
                .tint(AppColors.primary)
            } else {
              Image(systemName: "arrow.clockwise")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(AppColors.primary)
            }
          }
          .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .disabled(nearbyVM.isRefreshing)
        .accessibilityLabel("Atualizar busca")
      }
      .padding(.horizontal, 16)
      .padding(.top, 16)

      // Badge indicando fonte Minha Base
      HStack(spacing: 4) {
        Image(systemName: "checkmark.seal.fill")
          .font(.system(size: 10))
        Text("Minha Base")
          .font(.caption2)
      }
      .foregroundStyle(AppColors.textSecondary)
      .padding(.horizontal, 8)
      .padding(.vertical, 4)
      .background(AppColors.divider.opacity(0.5), in: Capsule())
      .padding(.horizontal, 16)

      // Lista plana ordenada por distância (layout simplificado)
      nearbyResultsList(nearbyVM: nearbyVM, linkOpener: linkOpener)
        .padding(.bottom, 16)
    }
    .background(AppColors.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
  }

  /// Lista plana ordenada por distância (layout simplificado, sem agrupamento)
  @ViewBuilder
  private func nearbyResultsList(nearbyVM: NearbyModeViewModel, linkOpener: ExternalLinkOpener) -> some View {
    LazyVStack(spacing: 12) {
      ForEach(Array(nearbyVM.sortedResultsFlat.enumerated()), id: \.element.displayId) { index, item in
        nearbyItemCard(item: item, index: index, nearbyVM: nearbyVM, linkOpener: linkOpener)
      }
    }
    .padding(.horizontal, 16)
  }

  @ViewBuilder
  private func nearbyGroupedList(nearbyVM: NearbyModeViewModel, linkOpener: ExternalLinkOpener) -> some View {
    LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
      ForEach(nearbyVM.visibleBrackets, id: \.self) { bracket in
        Section {
          nearbyBracketContent(bracket: bracket, nearbyVM: nearbyVM, linkOpener: linkOpener)
        } header: {
          DistanceGroupHeaderView(
            bracket: bracket,
            count: nearbyVM.groupedResults[bracket]?.count ?? 0
          )
        }
      }
    }
  }

  @ViewBuilder
  private func nearbyBracketContent(bracket: DistanceBracket, nearbyVM: NearbyModeViewModel, linkOpener: ExternalLinkOpener) -> some View {
    if let items = nearbyVM.groupedResults[bracket] {
      ForEach(Array(items.enumerated()), id: \.element.displayId) { index, item in
        nearbyItemCard(item: item, index: index, nearbyVM: nearbyVM, linkOpener: linkOpener)
      }
    }
  }

  @ViewBuilder
  private func nearbyItemCard(item: any NearbyDisplayable, index: Int, nearbyVM: NearbyModeViewModel, linkOpener: ExternalLinkOpener) -> some View {
    UnifiedRestaurantCard(
      item: item,
      onTap: {
        // Navegar para detalhes baseado no tipo de item
        if let restaurant = item as? Restaurant {
          router.pushOverlay(.result(restaurantId: restaurant.id))
        } else if let place = item as? NearbyPlace {
          router.pushOverlay(.nearbyPlaceResult(place))
        }
      },
      onExternalAction: { action in
        // Tratar ações externas baseado no tipo de item
        if let restaurant = item as? Restaurant {
          handleNearbyExternalAction(action, for: restaurant, linkOpener: linkOpener)
        } else if let place = item as? NearbyPlace {
          handleAppleMapsQuickAction(action, for: place, linkOpener: linkOpener)
        }
      }
    )
    .padding(.vertical, 6)
    .transition(.opacity.combined(with: .move(edge: .top)))
    .animation(
      reduceMotion ? .none : .easeOut(duration: 0.3).delay(Double(index) * 0.05),
      value: nearbyVM.searchState
    )
  }

  /// Handler for UnifiedRestaurantCard using ExternalAction
  private func handleNearbyExternalAction(
    _ action: ExternalAction,
    for restaurant: Restaurant,
    linkOpener: ExternalLinkOpener
  ) {
    switch action {
    case .tripAdvisor:
      if let url = restaurant.tripAdvisorURL {
        linkOpener.openTripAdvisor(url: url)
      }
    case .ifood:
      if let url = restaurant.iFoodURL {
        linkOpener.openIFood(url: url)
      }
    case .ride99:
      linkOpener.openRideOrRoute(
        ride99URL: restaurant.ride99URL,
        restaurantName: restaurant.name,
        latitude: restaurant.lat,
        longitude: restaurant.lng
      )
    case .maps:
      linkOpener.openRouteInMaps(
        name: restaurant.name,
        latitude: restaurant.lat,
        longitude: restaurant.lng
      )
    }
  }

  // MARK: - Apple Maps Results View

  private func appleMapsResultsView(places: [NearbyPlace], nearbyVM: NearbyModeViewModel) -> some View {
    let linkOpener = ExternalLinkOpener(openURL: openURL)

    return VStack(alignment: .leading, spacing: 12) {
      // Header com contagem e botão de atualizar com spinner
      HStack {
        HStack(spacing: 6) {
          Image(systemName: "map.fill")
            .font(.system(size: 14))
            .foregroundStyle(AppColors.accent)

          Text("\(places.count) lugares encontrados")
            .font(.headline)
            .foregroundStyle(AppColors.textPrimary)
        }

        Spacer()

        Button {
          Task {
            await nearbyVM.refreshSearch()
          }
        } label: {
          Group {
            if nearbyVM.isRefreshing {
              ProgressView()
                .scaleEffect(0.8)
                .tint(AppColors.primary)
            } else {
              Image(systemName: "arrow.clockwise")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(AppColors.primary)
            }
          }
          .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .disabled(nearbyVM.isRefreshing)
        .accessibilityLabel("Atualizar busca")
      }
      .padding(.horizontal, 16)
      .padding(.top, 16)

      // Badge indicando fonte Apple Maps
      HStack(spacing: 4) {
        Image(systemName: "apple.logo")
          .font(.system(size: 10))
        Text("via Apple Maps")
          .font(.caption2)
      }
      .foregroundStyle(AppColors.textSecondary)
      .padding(.horizontal, 8)
      .padding(.vertical, 4)
      .background(AppColors.divider.opacity(0.5), in: Capsule())
      .padding(.horizontal, 16)

      // Lista plana ordenada por distância (layout simplificado)
      nearbyResultsList(nearbyVM: nearbyVM, linkOpener: linkOpener)
        .padding(.bottom, 16)
    }
    .background(AppColors.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
  }

  @ViewBuilder
  private func appleMapsGroupedList(nearbyVM: NearbyModeViewModel, linkOpener: ExternalLinkOpener) -> some View {
    LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
      ForEach(nearbyVM.visibleBrackets, id: \.self) { bracket in
        Section {
          appleMapsBracketContent(bracket: bracket, nearbyVM: nearbyVM, linkOpener: linkOpener)
        } header: {
          DistanceGroupHeaderView(
            bracket: bracket,
            count: nearbyVM.groupedResults[bracket]?.count ?? 0
          )
        }
      }
    }
  }

  @ViewBuilder
  private func appleMapsBracketContent(bracket: DistanceBracket, nearbyVM: NearbyModeViewModel, linkOpener: ExternalLinkOpener) -> some View {
    if let items = nearbyVM.groupedResults[bracket] {
      ForEach(Array(items.enumerated()), id: \.element.displayId) { index, item in
        appleMapsItemCard(item: item, index: index, nearbyVM: nearbyVM, linkOpener: linkOpener)
      }
    }
  }

  @ViewBuilder
  private func appleMapsItemCard(item: any NearbyDisplayable, index: Int, nearbyVM: NearbyModeViewModel, linkOpener: ExternalLinkOpener) -> some View {
    UnifiedRestaurantCard(
      item: item,
      onTap: {
        if let place = item as? NearbyPlace {
          router.pushOverlay(.nearbyPlaceResult(place))
        }
      },
      onExternalAction: { action in
        if let place = item as? NearbyPlace {
          handleAppleMapsQuickAction(action, for: place, linkOpener: linkOpener)
        }
      }
    )
    .padding(.horizontal, 16)
    .padding(.vertical, 6)
    .transition(.opacity.combined(with: .move(edge: .top)))
    .animation(
      reduceMotion ? .none : .easeOut(duration: 0.3).delay(Double(index) * 0.05),
      value: nearbyVM.searchState
    )
  }

  /// Handles quick actions for Apple Maps places
  private func handleAppleMapsQuickAction(
    _ action: ExternalAction,
    for place: NearbyPlace,
    linkOpener: ExternalLinkOpener
  ) {
    switch action {
    case .maps:
      linkOpener.openRouteInMaps(
        name: place.name,
        latitude: place.latitude,
        longitude: place.longitude
      )
    default:
      // Apple Maps places only support maps action
      break
    }
  }

  private var nearbyActionButton: some View {
    VStack(spacing: 8) {
      Button {
        guard let nearbyVM = nearbyViewModel else { return }
        nearbyVM.resetSession()
        Task {
          await nearbyVM.searchNearby()
          // Sortear baseado na fonte efetiva (considera SP-only)
          if nearbyVM.effectiveSource == .localBase {
            if !nearbyVM.nearbyRestaurants.isEmpty {
              if let restaurantId = nearbyVM.draw() {
                UserDefaults.standard.set(restaurantId, forKey: "pendingRestaurantId")
                router.pushOverlay(.roulette)
              }
            }
          } else {
            // Apple Maps: sortear um lugar e ir direto para detalhe
            if !nearbyVM.nearbyPlaces.isEmpty {
              if let place = nearbyVM.drawPlace() {
                // Navegar diretamente para o detalhe do lugar
                router.pushOverlay(.nearbyPlaceResult(place))
              }
            }
          }
        }
      } label: {
        HStack(spacing: 10) {
          if nearbyViewModel?.searchState.isLoading == true {
            ProgressView()
              .tint(AppColors.textPrimary)
          } else {
            Image(systemName: "location.fill")
              .font(.system(size: 18, weight: .semibold))
          }
          Text("Sortear perto de mim")
        }
        .font(.headline)
        .foregroundStyle(AppColors.textPrimary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(AppColors.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: AppColors.accent.opacity(0.3), radius: 12, y: 4)
      }
      .disabled(nearbyViewModel?.searchState.isLoading == true)
      .accessibilityLabel("Sortear perto de mim")
      .accessibilityHint("Sorteia um restaurante próximo à sua localização")
      .accessibilityAddTraits(.isButton)

      // Hint contextual
      nearbyButtonHint
    }
    .padding(.horizontal, 24)
    .padding(.vertical, 12)
  }

  /// Hint contextual para o botão nearby
  private var nearbyButtonHint: some View {
    let sourceText = nearbyViewModel?.effectiveSource == .localBase ? "Minha Base" : "Apple Maps"
    let radiusText = "\(nearbyViewModel?.radiusKm ?? 3)km"

    return Text("Buscando via \(sourceText) • Raio de \(radiusText)")
      .font(.caption)
      .foregroundStyle(AppColors.textSecondary)
      .frame(maxWidth: .infinity)
  }


  private var currentCityDisplayName: String {
    guard let key = AppSettingsStorage.selectedCityKey else {
      return "Qualquer lugar (Perto de mim)"
    }
    let parts = key.split(separator: "|", maxSplits: 1)
    guard parts.count == 2 else { return key }
    return "\(parts[0]), \(parts[1])"
  }

  // MARK: - My List Sections

  private func desiredTagsSection(vm: PreferencesViewModel) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Categorias")
        .font(.headline)
        .foregroundStyle(AppColors.textPrimary)

      FlowLayout(spacing: 8) {
        ForEach(vm.availableCuisines) { cuisine in
          TagChip(
            label: cuisine.displayName,
            isSelected: vm.selectedCuisines.contains(cuisine)
          ) {
            vm.toggleCuisine(cuisine)
          }
        }
      }
    }
  }

  private func radiusSection(vm: PreferencesViewModel) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Raio")
        .font(.headline)
        .foregroundStyle(AppColors.textPrimary)

      HStack(spacing: 8) {
        ForEach(radiusOptions, id: \.self) { option in
          let label = option.map { "\($0)km" } ?? "Todos"
          let isSelected = vm.selectedRadius == option
          Button {
            vm.selectedRadius = option
          } label: {
            Text(label)
              .font(.subheadline.weight(.medium))
              .foregroundStyle(isSelected ? AppColors.textPrimary : AppColors.textSecondary)
              .padding(.horizontal, 14)
              .padding(.vertical, 8)
              .background(
                isSelected ? AppColors.primary : AppColors.surface,
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
              )
              .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                  .stroke(isSelected ? AppColors.primary : AppColors.divider, lineWidth: 1)
              )
          }
          .buttonStyle(.plain)
        }
      }
    }
  }

  private func priceTierSection(vm: PreferencesViewModel) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Faixa de Preço")
        .font(.headline)
        .foregroundStyle(AppColors.textPrimary)

      HStack(spacing: 8) {
        ForEach(priceTierOptions, id: \.self) { tier in
          let label = tier?.symbol ?? "Todos"
          let isSelected = vm.selectedPriceTier == tier
          Button {
            vm.selectedPriceTier = tier
          } label: {
            Text(label)
              .font(.subheadline.weight(.medium))
              .foregroundStyle(isSelected ? AppColors.textPrimary : AppColors.textSecondary)
              .padding(.horizontal, 14)
              .padding(.vertical, 8)
              .background(
                isSelected ? AppColors.primary : AppColors.surface,
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
              )
              .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                  .stroke(isSelected ? AppColors.primary : AppColors.divider, lineWidth: 1)
              )
          }
          .buttonStyle(.plain)
        }
      }
    }
  }
  
  private func ratingPrioritySection(vm: PreferencesViewModel) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 6) {
        Image(systemName: "star.fill")
          .font(.system(size: 14))
          .foregroundStyle(AppColors.primary)
        
        Text("Bem Avaliados")
          .font(.headline)
          .foregroundStyle(AppColors.textPrimary)
      }

      HStack(spacing: 8) {
        ForEach(RatingPriority.allCases) { priority in
          let isSelected = vm.ratingPriority == priority
          Button {
            vm.ratingPriority = priority
          } label: {
            Text(priority.label)
              .font(.subheadline.weight(.medium))
              .foregroundStyle(isSelected ? AppColors.textPrimary : AppColors.textSecondary)
              .padding(.horizontal, 14)
              .padding(.vertical, 8)
              .background(
                isSelected ? AppColors.primary : AppColors.surface,
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
              )
              .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                  .stroke(isSelected ? AppColors.primary : AppColors.divider, lineWidth: 1)
              )
          }
          .buttonStyle(.plain)
        }
      }
    }
  }

  private func avoidTagsSection(vm: PreferencesViewModel) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Evitar")
        .font(.headline)
        .foregroundStyle(AppColors.error)

      FlowLayout(spacing: 8) {
        ForEach(vm.availableCuisines) { cuisine in
          TagChip(
            label: cuisine.displayName,
            isSelected: vm.avoidCuisines.contains(cuisine)
          ) {
            vm.toggleAvoidCuisine(cuisine)
          }
        }
      }
    }
  }

  // MARK: - Tools Section
  
  private var toolsSection: some View {
    VStack(alignment: .leading, spacing: 12) {
      // Header colapsável
      Button {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
          showToolsSection.toggle()
        }
      } label: {
        HStack {
          Image(systemName: "wrench.and.screwdriver")
            .font(.system(size: 16, weight: .medium))
          
          Text("Ferramentas")
            .font(.headline)
          
          Spacer()
          
          Image(systemName: showToolsSection ? "chevron.up" : "chevron.down")
            .font(.system(size: 14, weight: .medium))
        }
        .foregroundStyle(AppColors.textSecondary)
      }
      .buttonStyle(.plain)
      
      if showToolsSection {
        VStack(spacing: 12) {
          // Botão de enriquecer localizações
          enrichLocationButton

          Divider()
            .background(AppColors.divider)

          // Botão de buscar imagens Look Around
          lookAroundImagesButton
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
      }
    }
    .padding(16)
    .background(AppColors.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
  }
  
  private var enrichLocationButton: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text("Atualizar Localizações")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(AppColors.textPrimary)
          
          Text(enrichmentManager.statusMessage)
            .font(.caption)
            .foregroundStyle(enrichmentManager.isCancelling ? AppColors.warning : AppColors.textSecondary)
            .animation(.easeInOut, value: enrichmentManager.statusMessage)
        }
        
        Spacer()
        
        if enrichmentManager.isRunning {
          // Botão de cancelar durante execução
          Button {
            enrichmentManager.cancel()
          } label: {
            if enrichmentManager.isCancelling {
              ProgressView()
                .tint(AppColors.error)
                .frame(width: 36, height: 36)
            } else {
              Image(systemName: "stop.fill")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(AppColors.error)
                .frame(width: 36, height: 36)
                .background(AppColors.error.opacity(0.1), in: Circle())
            }
          }
          .buttonStyle(.plain)
          .disabled(enrichmentManager.isCancelling)
          .accessibilityLabel("Cancelar atualização")
          .accessibilityHint("Toque para interromper a atualização de localizações")
        } else {
          // Botão de iniciar
          Button {
            Task {
              await enrichmentManager.startEnrichment()
            }
          } label: {
            Image(systemName: "arrow.triangle.2.circlepath")
              .font(.system(size: 18, weight: .medium))
              .foregroundStyle(AppColors.primary)
              .frame(width: 36, height: 36)
              .background(AppColors.primary.opacity(0.1), in: Circle())
          }
          .buttonStyle(.plain)
          .accessibilityLabel("Atualizar localizações")
          .accessibilityHint("Toque para iniciar a atualização de localizações via Apple Maps")
        }
      }
      
      // Barra de progresso
      if enrichmentManager.isRunning {
        ProgressView(value: enrichmentManager.progress)
          .tint(enrichmentManager.isCancelling ? AppColors.warning : AppColors.success)
          .animation(.easeInOut, value: enrichmentManager.progress)
      }
      
      // Resultado do último batch
      if let result = enrichmentManager.lastResult, !enrichmentManager.isRunning {
        HStack(spacing: 12) {
          Label("\(result.success)", systemImage: "checkmark.circle.fill")
            .font(.caption)
            .foregroundStyle(AppColors.success)
          
          Label("\(result.failed)", systemImage: "xmark.circle.fill")
            .font(.caption)
            .foregroundStyle(AppColors.error)
          
          Label("\(result.skipped)", systemImage: "arrow.right.circle.fill")
            .font(.caption)
            .foregroundStyle(AppColors.textSecondary)
          
          if result.cancelled {
            Label("Cancelado", systemImage: "exclamationmark.circle.fill")
              .font(.caption)
              .foregroundStyle(AppColors.warning)
          }
        }
      }
    }
  }

  private var lookAroundImagesButton: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text("Buscar imagens (Look Around)")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(AppColors.textPrimary)

          Text(lookAroundManager.statusMessage)
            .font(.caption)
            .foregroundStyle(lookAroundManager.isCancelling ? AppColors.warning : AppColors.textSecondary)
            .animation(.easeInOut, value: lookAroundManager.statusMessage)
        }

        Spacer()

        if lookAroundManager.isRunning {
          // Botão de cancelar durante execução
          Button {
            lookAroundManager.cancel()
          } label: {
            if lookAroundManager.isCancelling {
              ProgressView()
                .tint(AppColors.error)
                .frame(width: 36, height: 36)
            } else {
              Image(systemName: "stop.fill")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(AppColors.error)
                .frame(width: 36, height: 36)
                .background(AppColors.error.opacity(0.1), in: Circle())
            }
          }
          .buttonStyle(.plain)
          .disabled(lookAroundManager.isCancelling)
          .accessibilityLabel("Cancelar busca de imagens")
          .accessibilityHint("Toque para interromper a busca de fotos Look Around")
        } else {
          // Botão de iniciar
          Button {
            Task {
              await lookAroundManager.start()
            }
          } label: {
            Image(systemName: "photo.on.rectangle.angled")
              .font(.system(size: 18, weight: .medium))
              .foregroundStyle(AppColors.primary)
              .frame(width: 36, height: 36)
              .background(AppColors.primary.opacity(0.1), in: Circle())
          }
          .buttonStyle(.plain)
          .accessibilityLabel("Buscar imagens Look Around")
          .accessibilityHint("Toque para buscar fotos Look Around da Apple para restaurantes sem imagem")
        }
      }

      // Barra de progresso
      if lookAroundManager.isRunning {
        ProgressView(value: lookAroundManager.progress)
          .tint(lookAroundManager.isCancelling ? AppColors.warning : AppColors.success)
          .animation(.easeInOut, value: lookAroundManager.progress)
      }

      // Resultado do último batch
      if let result = lookAroundManager.lastResult, !lookAroundManager.isRunning {
        HStack(spacing: 12) {
          Label("\(result.success)", systemImage: "checkmark.circle.fill")
            .font(.caption)
            .foregroundStyle(AppColors.success)

          Label("\(result.skipped)", systemImage: "arrow.right.circle.fill")
            .font(.caption)
            .foregroundStyle(AppColors.textSecondary)

          if result.cancelled {
            Label("Cancelado", systemImage: "exclamationmark.circle.fill")
              .font(.caption)
              .foregroundStyle(AppColors.warning)
          }
        }
      }
    }
  }

  private func sortButton(vm: PreferencesViewModel) -> some View {
    VStack(spacing: 8) {
      Button {
        vm.resetSession()
        if let restaurantId = vm.draw() {
          // Store picked id for roulette to consume
          UserDefaults.standard.set(restaurantId, forKey: "pendingRestaurantId")
          router.pushOverlay(.roulette)
        } else {
          showNoResultsAlert = true
        }
      } label: {
        HStack(spacing: 10) {
          Image(systemName: "shuffle")
            .font(.system(size: 18, weight: .semibold))
          Text("Sortear agora")
        }
        .font(.headline)
        .foregroundStyle(AppColors.textPrimary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(AppColors.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: AppColors.primary.opacity(0.3), radius: 12, y: 4)
      }
      .accessibilityLabel("Sortear agora")

      // Hint contextual
      sortButtonHint(vm: vm)
    }
    .padding(.horizontal, 24)
    .padding(.vertical, 12)
    .alert("Nenhum restaurante encontrado", isPresented: $showNoResultsAlert) {
      Button("OK", role: .cancel) { }
    } message: {
      Text("Não encontramos restaurantes com os filtros selecionados. Tente ajustar as tags ou remover filtros.")
    }
  }

  /// Hint contextual abaixo do botão de sorteio
  private func sortButtonHint(vm: PreferencesViewModel) -> some View {
    let activeFiltersCount = vm.selectedCuisines.count + (vm.selectedPriceTier != nil ? 1 : 0) + (vm.selectedRadius != nil ? 1 : 0)
    let hintText: String
    if activeFiltersCount > 0 {
      hintText = "Usando: Minha Lista com \(activeFiltersCount) filtro\(activeFiltersCount > 1 ? "s" : "") ativo\(activeFiltersCount > 1 ? "s" : "")"
    } else {
      hintText = "Usando: Minha Lista (todos os restaurantes)"
    }

    return Text(hintText)
      .font(.caption)
      .foregroundStyle(AppColors.textSecondary)
      .frame(maxWidth: .infinity)
      .accessibilityLabel(hintText)
  }

  // MARK: - Helpers

  /// Verifica se há alguma seleção de cuisines (desejadas ou evitar)
  private func hasSelection(vm: PreferencesViewModel) -> Bool {
    !vm.selectedCuisines.isEmpty || !vm.avoidCuisines.isEmpty
  }

  private func initializeViewModel() {
    guard viewModel == nil else { return }
    let repo = SwiftDataRestaurantRepository(context: modelContext)
    let visitRepo = SwiftDataVisitRepository(context: modelContext)

    // ViewModel para "Minha Lista" com SmartRouletteService (anti-repetição)
    let vm = PreferencesViewModel(restaurantRepository: repo, visitRepository: visitRepo)
    vm.loadCuisines()
    viewModel = vm
    
    // ViewModel para "Perto de mim"
    let nearbyVM = NearbyModeViewModel(
      locationManager: locationManager,
      restaurantRepository: repo
    )
    nearbyViewModel = nearbyVM
    
    // Configurar o manager de enriquecimento
    enrichmentManager.configure(with: repo)
    lookAroundManager.configure(with: repo)
  }
}

#Preview {
  PreferencesView()
    .environment(AppRouter())
    .modelContainer(for: RestaurantModel.self, inMemory: true)
}
