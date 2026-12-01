//
//  RootViews.swift
//  ChooseThere V2
//
//  The v2 root: the two tabs, or the recovery screen when the data cannot open (BR1.3).
//

import SwiftUI

struct V2RootView: View {
  let app: AppModel

  var body: some View {
    Group {
      if let services = app.services {
        TabView {
          SortearView(services: services)
            .tabItem { Label("Sortear", systemImage: "dice") }
          VisitsView(services: services)
            .tabItem { Label("Visitas", systemImage: "list.bullet") }
        }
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
