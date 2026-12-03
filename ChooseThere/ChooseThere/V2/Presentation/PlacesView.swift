//
//  PlacesView.swift
//  ChooseThere V2
//
//  The Lugares tab: every saved place in alphabetical order, with search and one
//  cuisine at a time (BR16.1 to BR16.3).
//

import SwiftUI

/// Where a push on the Lugares and Quero ir tabs goes.
struct PlaceRoute: Hashable {
  let id: String
}

struct PlacesView: View {
  private let services: AppServices
  private let router: ReminderRouter
  @State private var model: PlacesModel
  @State private var path: [PlaceRoute] = []
  @State private var adding = false
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  init(services: AppServices, router: ReminderRouter) {
    self.services = services
    self.router = router
    _model = State(initialValue: PlacesModel(places: services.places))
  }

  var body: some View {
    NavigationStack(path: $path) {
      ScrollView {
        LazyVStack(alignment: .leading, spacing: Theme.Space.l) {
          if model.state == .failed {
            failure
          } else if model.state == .ready {
            if model.emptyKind != .noPlaces { filters }
            content
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.margin)
      }
      .background(Theme.background)
      .navigationTitle("Lugares")
      .toolbar {
        ToolbarItem(placement: .primaryAction) {
          Button {
            adding = true
          } label: {
            Label("Adicionar um lugar", systemImage: "plus")
          }
          .accessibilityIdentifier("places.add")
        }
      }
      .searchable(
        text: Binding(get: { model.query.text }, set: { model.query.text = $0 }),
        placement: .navigationBarDrawer(displayMode: .always),
        prompt: "Buscar por nome, bairro ou cozinha"
      )
      .navigationDestination(for: PlaceRoute.self) { route in
        if let place = model.place(id: route.id) {
          PlaceDetailView(services: services, router: router, place: place) {
            path.removeAll()
            model.load()
          }
        }
      }
    }
    .onAppear { model.load() }
    .onChange(of: scenePhase) {
      if scenePhase == .active { model.load() }
    }
    .sheet(isPresented: $adding) {
      PlaceEditorView(services: services, editing: nil, router: router) { result in
        adding = false
        model.load()
        if case .openExisting(let existing) = result { path = [PlaceRoute(id: existing.id)] }
      }
    }
  }

  // MARK: - Pieces

  private var failure: some View {
    VStack(alignment: .leading, spacing: Theme.Space.m) {
      Text(model.error ?? "Não deu para carregar os lugares.")
        .foregroundStyle(Theme.textPrimary)
        .announcing(model.error ?? "Não deu para carregar os lugares.")
        .accessibilityIdentifier("places.error")
      Button("Tentar de novo") { model.load() }
        .buttonStyle(TextActionStyle())
        .accessibilityIdentifier("places.retry")
    }
  }

  @ViewBuilder
  private var content: some View {
    switch model.emptyKind {
    case .noPlaces:
      VStack(alignment: .leading, spacing: Theme.Space.m) {
        Text("Sua lista está vazia.")
          .font(Theme.board)
          .foregroundStyle(Theme.textPrimary)
          .accessibilityIdentifier("places.empty")
        Button("Adicionar um lugar") { adding = true }
          .buttonStyle(CapsuleActionStyle())
          .accessibilityIdentifier("places.emptyAdd")
      }
    case .noMatch:
      VStack(alignment: .leading, spacing: Theme.Space.m) {
        Text("Nenhum lugar bate com a busca.")
          .foregroundStyle(Theme.textSecondary)
          .accessibilityIdentifier("places.noMatch")
        Button("Limpar a busca") { model.clearQuery() }
          .buttonStyle(TextActionStyle())
          .accessibilityIdentifier("places.clear")
      }
    case nil:
      ForEach(model.items) { place in
        row(place)
      }
    }
  }

  /// One at a time, marked with a sign and a stroke, never by color alone.
  private var filters: some View {
    let layout =
      dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s))
      : AnyLayout(FlowLayout(spacing: Theme.Space.m))
    return layout {
      filterButton("Todas", cuisine: nil, id: "all")
      ForEach(Cuisine.allCases.sorted { $0.sortOrder < $1.sortOrder }) { cuisine in
        filterButton(cuisine.displayName, cuisine: cuisine, id: cuisine.rawValue)
      }
    }
  }

  private func filterButton(_ title: String, cuisine: Cuisine?, id: String) -> some View {
    let selected = model.query.cuisine == cuisine
    return Button {
      model.query.cuisine = cuisine
    } label: {
      Text(selected ? "✓ \(title)" : title)
        .font(Theme.meta)
        .underline(selected)
        .foregroundStyle(selected ? Theme.accent : Theme.textPrimary)
        .frame(minWidth: Theme.target, minHeight: Theme.target)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(title)
    .accessibilityAddTraits(selected ? .isSelected : [])
    .accessibilityIdentifier("places.filter.\(id)")
  }

  private func row(_ place: SavedPlace) -> some View {
    NavigationLink(value: PlaceRoute(id: place.id)) {
      VStack(alignment: .leading, spacing: Theme.Space.xs) {
        Text(verbatim: place.name)
          .font(Theme.board)
          .tracking(Theme.nameTracking)
          .foregroundStyle(Theme.textPrimary)
        Text(verbatim: subtitle(of: place))
          .font(Theme.meta)
          .foregroundStyle(Theme.textSecondary)
      }
      .multilineTextAlignment(.leading)
      .frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("places.row")
  }

  private func subtitle(of place: SavedPlace) -> String {
    var parts = [place.cuisine.displayName]
    if let neighborhood = place.neighborhood, !neighborhood.isEmpty { parts.append(neighborhood) }
    if place.wantToGo { parts.append("Quero ir") }
    if model.lacksPosition(place) { parts.append("Sem localização") }
    return parts.joined(separator: " · ")
  }
}
