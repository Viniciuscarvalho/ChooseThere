//
//  ChooseThereApp.swift
//  ChooseThere
//
//  Created by Vinicius Carvalho Marques on 12/18/25.
//

import OSLog
import SwiftData
import SwiftUI

@main
struct ChooseThereApp: App {
  private static let logger = Logger(subsystem: "ChooseThere", category: "AppBootstrap")

  @State private var router = AppRouter()
  @State private var showLocationOnboarding = false
  @State private var locationManager = LocationManager()
  @State private var containerState: ContainerState = Self.makeContainer()
  @State private var showResetConfirmation = false

  /// Result of attempting to open the on-disk SwiftData store.
  ///
  /// IMPORTANT: unlike the previous implementation, a failure here NEVER triggers an
  /// automatic delete of `default.store`. Deleting the store is destructive (it wipes
  /// every restaurant, favorite, and visit the user has) and must only ever happen from
  /// an explicit, confirmed tap in `recoveryView`.
  enum ContainerState {
    case ready(ModelContainer)
    case failed(Error)
  }

  var body: some Scene {
    WindowGroup {
      switch containerState {
      case .ready(let container):
        ContentView()
          .environment(router)
          .onAppear {
            RestaurantSeeder.seedIfNeeded(context: container.mainContext)
            CuisineBackfillMigration.runIfNeeded(context: container.mainContext)
            checkAndShowLocationOnboarding()
          }
          .sheet(isPresented: $showLocationOnboarding) {
            LocationOnboardingView(
              locationManager: locationManager,
              onPermissionGranted: {
                AppSettingsStorage.markLocationPermissionGranted()
              },
              onSkip: {
                AppSettingsStorage.markLocationOnboardingSkipped()
              }
            )
            .interactiveDismissDisabled()
          }
          .modelContainer(container)

      case .failed(let error):
        recoveryView(error: error)
      }
    }
  }

  // MARK: - Container bootstrap

  private static func makeContainer() -> ContainerState {
    let schema = Schema([
      RestaurantModel.self,
      VisitModel.self,
    ])
    let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

    do {
      let container = try ModelContainer(for: schema, configurations: [modelConfiguration])
      return .ready(container)
    } catch {
      logger.error("Failed to open ModelContainer: \(error.localizedDescription)")
      return .failed(error)
    }
  }

  /// Deletes the on-disk SwiftData store files. Only ever invoked from the confirmed
  /// destructive action in `recoveryView` — never automatically.
  private static func deleteStoreFilesAndRecreate() {
    let fileManager = FileManager.default
    if let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
      for suffix in ["", "-shm", "-wal"] {
        let url = appSupport.appendingPathComponent("default.store\(suffix)")
        try? fileManager.removeItem(at: url)
      }
      logger.warning("User confirmed data reset: deleted on-disk store files.")
    }
  }

  // MARK: - Recovery UI

  /// Shown instead of a silent data wipe when the store fails to open. Offers a
  /// non-destructive retry (the failure may be transient) and a clearly-labeled
  /// destructive reset gated behind a confirmation dialog. After either path succeeds,
  /// the normal app loads and a backup can be restored from Ajustes as usual.
  private func recoveryView(error: Error) -> some View {
    StateView(
      type: .error,
      icon: "externaldrive.badge.exclamationmark",
      title: "Não foi possível abrir seus dados",
      message: """
      Isso pode acontecer após uma atualização ou um fechamento inesperado do app. \
      Nada foi apagado. Tente novamente ou, se o problema persistir, apague os dados \
      locais e restaure um backup em Ajustes.

      Detalhe técnico: \(error.localizedDescription)
      """,
      style: .fullscreen,
      primaryAction: StateView.StateAction(title: "Tentar novamente", style: .primary) {
        containerState = Self.makeContainer()
      },
      secondaryAction: StateView.StateAction(title: "Apagar dados e recomeçar", style: .destructive) {
        showResetConfirmation = true
      }
    )
    .confirmationDialog(
      "Apagar todos os dados locais?",
      isPresented: $showResetConfirmation,
      titleVisibility: .visible
    ) {
      Button("Apagar e recomeçar", role: .destructive) {
        Self.deleteStoreFilesAndRecreate()
        containerState = Self.makeContainer()
      }
      Button("Cancelar", role: .cancel) {}
    } message: {
      Text("Restaurantes, favoritos e histórico salvos neste dispositivo serão apagados. Você poderá restaurar um backup em Ajustes depois de recomeçar.")
    }
  }

  // MARK: - Location Onboarding

  /// Verifica se deve mostrar onboarding de localização
  private func checkAndShowLocationOnboarding() {
    // Só mostrar se:
    // 1. Nunca mostrou antes
    // 2. Não tem permissão já concedida
    let shouldShow = !AppSettingsStorage.hasShownLocationOnboarding &&
                     !locationManager.status.isAuthorized

    if shouldShow {
      // Delay pequeno para evitar apresentação no frame inicial
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
        showLocationOnboarding = true
      }
    }
  }
}
