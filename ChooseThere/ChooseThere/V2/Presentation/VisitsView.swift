//
//  VisitsView.swift
//  ChooseThere V2
//
//  "Falta registrar", the filters and the list of visits; a tap on one edits it
//  (US3.1, US3.4). It also opens the record a tapped reminder asks for (BR9.4).
//

import SwiftUI

struct VisitsView: View {
  /// The one form on screen: a new record or an edit.
  private enum OpenForm: Identifiable {
    case record(PendingBora)
    case edit(PlaceVisit)

    var id: String {
      switch self {
      case .record(let pending): "record.\(pending.id)"
      case .edit(let visit): "edit.\(visit.id)"
      }
    }
  }

  private let services: AppServices
  private let router: ReminderRouter
  private let isSelected: Bool
  @State private var model: VisitsModel
  @State private var form: OpenForm?
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  init(services: AppServices, router: ReminderRouter, isSelected: Bool) {
    self.services = services
    self.router = router
    self.isSelected = isSelected
    _model = State(initialValue: VisitsModel(visits: services.visits))
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        LazyVStack(alignment: .leading, spacing: Theme.Space.l) {
          if !model.items.isEmpty {
            filters
          }
          if let error = model.error {
            if model.items.isEmpty {
              StateCard(
                prop: .crack, title: "O prato escorregou.", message: error,
                messageID: "visits.error",
                action: ("Tentar de novo", "visits.retry", { model.load() }))
            } else {
              Text(error)
                .foregroundStyle(Theme.textPrimary)
                .accessibilityIdentifier("visits.error")
            }
          }
          if let pending = model.pending {
            pendingSection(pending)
          }
          if let message = model.emptyMessage {
            StateCard(
              prop: model.items.isEmpty ? .stamp : .filters,
              title: model.items.isEmpty ? "Diário em branco." : "Nada neste filtro.",
              message: message, messageID: "visits.empty")
          }
          if model.offersShowAll {
            Button("Ver todas") { model.showAll() }
              .buttonStyle(TextActionStyle())
              .accessibilityIdentifier("visits.showAll")
          }
          ForEach(model.filteredItems) { visit in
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
              CountText.visits(model.items.count)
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
    // The reminder's destination, once this tab is showing and nothing is open.
    .task(id: isSelected && router.canAct) {
      guard isSelected, let destination = router.take() else { return }
      if let pending = model.follow(destination) {
        present(.record(pending))
      }
    }
    .fullScreenCover(item: $form, onDismiss: formClosed) { form in
      switch form {
      case .record(let pending):
        RecordView(
          pending: pending, visits: services.visits,
          onSaved: { services.review?.visitSaved($0) })
      case .edit(let visit):
        RecordView(
          editing: visit, visits: services.visits,
          onSaved: { services.review?.visitSaved($0) })
      }
    }
  }

  private func present(_ next: OpenForm) {
    router.isFormOpen = true
    form = next
  }

  private func formClosed() {
    router.isFormOpen = false
    model.load()
  }

  /// One at a time, marked with a sign and a stroke, never by color alone.
  private var filters: some View {
    let layout =
      dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s))
      : AnyLayout(FlowLayout(spacing: Theme.Space.m))
    return layout {
      ForEach(VisitFilter.allCases, id: \.self) { filter in
        let selected = model.filter == filter
        Button {
          model.filter = filter
        } label: {
          Text(selected ? "✓ \(title(filter))" : title(filter))
            .font(Theme.meta)
            .underline(selected)
            .foregroundStyle(selected ? Theme.accent : Theme.textPrimary)
            .frame(minWidth: Theme.target, minHeight: Theme.target)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title(filter))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("visits.filter.\(filter)")
      }
    }
  }

  private func title(_ filter: VisitFilter) -> String {
    switch filter {
    case .todos: "Todos"
    case .melhores: "Melhores"
    case .voltaria: "Voltaria"
    case .combinou: "Combinou"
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
      Button("Registrar") { present(.record(pending)) }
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
    return Button {
      if let loaded = model.open(visit.id) {
        present(.edit(loaded))
      }
    } label: {
      VStack(alignment: .leading, spacing: Theme.Space.xs) {
        Text(visit.restaurantName)
          .font(Theme.board)
          .tracking(Theme.nameTracking)
          .foregroundStyle(Theme.textPrimary)
        Text("Nota \(visit.rating) de 5 · \(day)")
          .font(Theme.meta)
          .foregroundStyle(Theme.textSecondary)
      }
      .multilineTextAlignment(.leading)
      .frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityHint("toque para editar")
    .accessibilityIdentifier("visits.row")
  }
}
