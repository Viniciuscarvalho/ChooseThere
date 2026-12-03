//
//  WantToGoView.swift
//  ChooseThere V2
//
//  The Quero ir tab: the marked places and "Sortear daqui" (BR19.4 to BR19.6).
//

import SwiftUI

struct WantToGoView: View {
  private let services: AppServices
  private let router: ReminderRouter
  @State private var model: WantToGoModel
  @Environment(\.scenePhase) private var scenePhase

  init(services: AppServices, router: ReminderRouter) {
    self.services = services
    self.router = router
    _model = State(
      initialValue: WantToGoModel(
        places: services.places, editing: services.editing, draw: services.draw))
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        LazyVStack(alignment: .leading, spacing: Theme.Space.l) {
          if let error = model.error {
            if model.items.isEmpty {
              StateCard(
                prop: .crack, title: "O prato escorregou.", message: error,
                messageID: "wantToGo.error",
                action: ("Tentar de novo", "wantToGo.retry", { model.load() }))
            } else {
              Text(verbatim: error)
                .foregroundStyle(Theme.textPrimary)
                .accessibilityIdentifier("wantToGo.error")
            }
          }
          if let message = model.emptyMessage {
            StateCard(
              prop: .pin, title: "Nada na fila ainda.", message: message,
              messageID: "wantToGo.empty")
          } else if !model.items.isEmpty {
            Text(model.countLabel)
              .font(Theme.meta)
              .foregroundStyle(Theme.textSecondary)
              .accessibilityIdentifier("wantToGo.count")
          }
          ForEach(model.items) { place in
            row(place)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.margin)
      }
      .background(Theme.background)
      .navigationTitle("Quero ir")
      .navigationDestination(for: PlaceRoute.self) { route in
        if let place = model.items.first(where: { $0.id == route.id }) {
          PlaceDetailView(services: services, router: router, place: place) { model.load() }
        }
      }
      .safeAreaInset(edge: .bottom) { actionBar }
    }
    .onAppear { model.load() }
    .onChange(of: scenePhase) {
      if scenePhase == .active { model.load() }
    }
    .onChange(of: model.round?.id) {
      if model.round != nil {
        router.isRoundOpen = true
        services.review?.cancelPending()
      }
    }
    // A tapped reminder ends the round before going to the record (BR9.4).
    .onChange(of: router.destination, initial: true) {
      if router.destination != nil { model.finishRound() }
    }
    .fullScreenCover(item: round, onDismiss: roundClosed) { round in
      DrawFlowView(
        round: round, order: model.items.map(\.id), services: services,
        onClose: model.finishRound)
    }
  }

  private var round: Binding<DrawRound?> {
    Binding(get: { model.round }, set: { if $0 == nil { model.finishRound() } })
  }

  private func roundClosed() {
    router.isRoundOpen = false
    model.load()
  }

  private func row(_ place: SavedPlace) -> some View {
    HStack(alignment: .top, spacing: Theme.Space.m) {
      NavigationLink(value: PlaceRoute(id: place.id)) {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
          Text(verbatim: place.name)
            .font(Theme.board)
            .tracking(Theme.nameTracking)
            .foregroundStyle(Theme.textPrimary)
          Text(verbatim: place.cuisine.displayName)
            .font(Theme.meta)
            .foregroundStyle(Theme.textSecondary)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("wantToGo.row")
      Button("Desmarcar") { model.removeMark(place) }
        .buttonStyle(TextActionStyle())
        .accessibilityLabel("Desmarcar \(place.name)")
        .accessibilityIdentifier("wantToGo.unmark")
    }
  }

  private var actionBar: some View {
    VStack(spacing: Theme.Space.s) {
      if let state = model.emptyState {
        Text(verbatim: state.message)
          .font(Theme.meta)
          .foregroundStyle(Theme.textSecondary)
          .multilineTextAlignment(.center)
          .accessibilityIdentifier("wantToGo.reason")
      }
      Button("Sortear daqui") { Task { await model.drawFromHere() } }
        .buttonStyle(CapsuleActionStyle())
        .disabled(!model.canDraw)
        .accessibilityIdentifier("wantToGo.draw")
    }
    .padding(.horizontal, Theme.Space.margin)
    .padding(.vertical, Theme.Space.m)
    .background(Theme.background)
  }
}
