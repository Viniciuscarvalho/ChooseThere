//
//  VisitsView.swift
//  ChooseThere V2
//
//  "Falta registrar" and the plain list of visits (US3.4).
//

import SwiftUI

struct VisitsView: View {
  private let services: AppServices
  @State private var model: VisitsModel
  @State private var recording: PendingBora?
  @Environment(\.scenePhase) private var scenePhase

  init(services: AppServices) {
    self.services = services
    _model = State(initialValue: VisitsModel(visits: services.visits))
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        LazyVStack(alignment: .leading, spacing: Theme.Space.l) {
          if let error = model.error {
            Text(error)
              .foregroundStyle(Theme.textPrimary)
              .accessibilityIdentifier("visits.error")
          }
          if let pending = model.pending {
            pendingSection(pending)
          }
          if model.items.isEmpty {
            Text("Registre a primeira depois de um Bora.")
              .foregroundStyle(Theme.textSecondary)
          }
          ForEach(model.items) { visit in
            row(visit)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The total, for VoiceOver and the walkthrough: the lazy list only holds the
        // rows near the screen. In the background, so it takes no space.
        .background(alignment: .top) {
          Color.clear
            .frame(height: 1)
            .accessibilityElement()
            .accessibilityLabel(
              model.items.count == 1 ? "1 visita" : "\(model.items.count) visitas"
            )
            .accessibilityIdentifier("visits.count")
        }
        .padding(Theme.Space.margin)
      }
      .background(Theme.background)
      .navigationTitle("Visitas")
    }
    .onAppear { model.load() }
    .onChange(of: scenePhase) {
      if scenePhase == .active { model.load() }
    }
    .fullScreenCover(item: $recording, onDismiss: { model.load() }) { pending in
      RecordView(pending: pending, visits: services.visits)
    }
  }

  private func pendingSection(_ pending: PendingBora) -> some View {
    VStack(alignment: .leading, spacing: Theme.Space.s) {
      Text("Falta registrar")
        .font(Theme.meta)
        .foregroundStyle(Theme.textSecondary)
        .accessibilityAddTraits(.isHeader)
      Text(pending.restaurantName)
        .font(Theme.board)
        .tracking(Theme.nameTracking)
        .foregroundStyle(Theme.textPrimary)
      Button("Registrar") { recording = pending }
        .buttonStyle(CapsuleActionStyle())
        .accessibilityIdentifier("visits.register")
      Button("Não fui") { model.notWent() }
        .buttonStyle(TextActionStyle())
        .accessibilityIdentifier("visits.notWent")
      Divider().overlay(Theme.separator)
    }
  }

  private func row(_ visit: PlaceVisit) -> some View {
    let day = visit.date.formatted(
      .dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "pt_BR")))
    return VStack(alignment: .leading, spacing: Theme.Space.xs) {
      Text(visit.restaurantName)
        .font(Theme.board)
        .tracking(Theme.nameTracking)
        .foregroundStyle(Theme.textPrimary)
      Text("Nota \(visit.rating) de 5 · \(day)")
        .font(Theme.meta)
        .foregroundStyle(Theme.textSecondary)
    }
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("visits.row")
  }
}
