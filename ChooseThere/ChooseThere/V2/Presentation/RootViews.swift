//
//  RootViews.swift
//  ChooseThere V2
//
//  The v2 root: the two tabs, or the recovery screen when the data cannot open (BR1.3).
//

import SwiftUI

struct V2RootView: View {
  let app: AppModel
  let router: ReminderRouter

  var body: some View {
    Group {
      if let services = app.services {
        LoadedRootView(services: services, router: router)
      } else if app.needsRecovery {
        RecoveryView(app: app)
      } else {
        Theme.background.ignoresSafeArea()
      }
    }
    .tint(Theme.accent)
    .environment(\.locale, Locale(identifier: "pt_BR"))
    .task { app.open() }
  }
}

/// The tabs, with the Settings behind the gear of "Sortear", the first opening over
/// them and the one-time notice about the v1 (BR24.2, BR24.3, BR24.13).
private struct LoadedRootView: View {
  let services: AppServices
  let router: ReminderRouter
  @State private var tab = AppTab.initial
  @State private var continuity: ContinuityModel?

  init(services: AppServices, router: ReminderRouter) {
    self.services = services
    self.router = router
    // The coordinator is made before the router exists, so the router is handed to it here.
    services.review?.inFlow = { ReviewPromptCoordinator.isInFlow(router) }
    _continuity = State(
      initialValue: services.backup.map { ContinuityModel(services: services, backup: $0) })
  }

  var body: some View {
    TabView(selection: $tab) {
      ForEach(AppTab.allCases, id: \.self) { tab in
        screen(tab)
          .tabItem { Label(tab.title, systemImage: tab.systemImage) }
          .tag(tab)
      }
    }
    // A tapped reminder goes to the visits, as soon as nothing is in the way.
    .onChange(of: router.canAct, initial: true) {
      if router.canAct { tab = AppTab.reminderDestination }
    }
    .fullScreenCover(isPresented: firstRun) {
      if let continuity { FirstRunView(model: continuity.onboarding) }
    }
    .sheet(isPresented: notice, onDismiss: { continuity?.dismissNotice() }) {
      if let continuity {
        V1NoticeSheet(
          onImport: { continuity.importFromNotice() }, onDismiss: { continuity.dismissNotice() })
      }
    }
  }

  private var firstRun: Binding<Bool> {
    Binding(get: { continuity?.showsFirstRun ?? false }, set: { _ in })
  }

  private var notice: Binding<Bool> {
    Binding(
      get: { continuity.map { !$0.showsFirstRun && $0.showsV1Notice } ?? false },
      set: { if !$0 { continuity?.dismissNotice() } })
  }

  @ViewBuilder
  private func screen(_ tab: AppTab) -> some View {
    switch tab {
    case .sortear: sortear
    case .lugares: PlacesView(services: services, router: router)
    case .queroIr: WantToGoView(services: services, router: router)
    case .visitas:
      VisitsView(services: services, router: router, isSelected: self.tab == .visitas)
    }
  }

  @ViewBuilder
  private var sortear: some View {
    if let continuity {
      NavigationStack {
        SortearView(services: services, router: router)
          .navigationTitle("Sortear")
          .navigationBarTitleDisplayMode(.inline)
          // Not a toolbar item: the bar clamps its buttons to 36 pt, below the 44 pt target
          // (BR25.5). A row under the bar keeps the real hit frame at Theme.target.
          .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
              Spacer()
              Button {
                continuity.openSettings()
              } label: {
                Image(systemName: "gearshape")
                  .frame(minWidth: Theme.target, minHeight: Theme.target)
                  .contentShape(Rectangle())
              }
              .accessibilityLabel("Ajustes")
              .accessibilityIdentifier("sortear.settings")
            }
            .padding(.horizontal, Theme.Space.margin)
          }
          .navigationDestination(isPresented: settingsOpen(continuity)) {
            if let settings = continuity.settings {
              AppSettingsView(model: settings, continuity: continuity, services: services)
            }
          }
      }
    } else {
      SortearView(services: services, router: router)
    }
  }

  private func settingsOpen(_ continuity: ContinuityModel) -> Binding<Bool> {
    Binding(
      get: { continuity.settings != nil },
      set: { if !$0 { continuity.closeSettings() } })
  }
}

struct RecoveryView: View {
  let app: AppModel
  @State private var confirmsErase = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Theme.Space.l) {
        Text("Não deu para abrir seus dados.")
          .font(Theme.board)
          .foregroundStyle(Theme.textPrimary)
          .accessibilityAddTraits(.isHeader)
        if let error = app.error {
          Text(error)
            .foregroundStyle(Theme.textSecondary)
            .accessibilityIdentifier("recovery.error")
        }
        Button("Tentar de novo") { app.retry() }
          .buttonStyle(CapsuleActionStyle())
          .accessibilityIdentifier("recovery.retry")
        Button("Apagar dados e recomeçar") { confirmsErase = true }
          .buttonStyle(TextActionStyle())
          .accessibilityIdentifier("recovery.erase")
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(Theme.Space.margin)
    }
    .background(Theme.background)
    .confirmationDialog(
      "Apagar dados e recomeçar?", isPresented: $confirmsErase, titleVisibility: .visible
    ) {
      Button("Apagar e recomeçar", role: .destructive) { app.eraseAndRestart() }
      Button("Cancelar", role: .cancel) {}
    } message: {
      Text(
        "Os lugares, as visitas e o Bora guardados nesta versão serão perdidos. Isso não pode ser desfeito."
      )
    }
  }
}
