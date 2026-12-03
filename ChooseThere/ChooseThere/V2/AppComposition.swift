//
//  AppComposition.swift
//  ChooseThere V2
//
//  Wires the live services. This is the only place that knows the concrete types.
//

import Foundation

@MainActor
enum AppComposition {
  static func makeAppModel() -> AppModel {
    #if DEBUG
      TimeSignpost.begin("abrir")
      TimeMarks.appCodeStarted()
    #endif
    let settings = SettingsStore()
    #if DEBUG
      UITestSupport.apply(to: settings)
    #endif
    let location = LocationService()
    let maps = MapsOpener()
    // Outside `open`, so erasing the data can cancel the reminder.
    let reminder = ReminderService()
    let launchedAt = Date()
    #if DEBUG
      let v1 = UITestSupport.v1Detection() ?? V1Detection()
    #else
      let v1 = V1Detection()
    #endif
    return AppModel(
      open: { () throws(DataStoreError) -> AppServices in
        let store = try DataStore()
        let places = PlacesService(
          store: store, settings: settings,
          images: LiveImageRemover(keepsV1Images: { v1.hasV1Data() }))
        let visits = VisitService(store: store, reminder: reminder)
        let draw = DrawService(
          places: places, visits: visits, location: location, settings: settings,
          nearby: MapKitNearbySearch())
        let images = PlaceImageProvider()
        let review = ReviewPromptCoordinator(
          visits: visits, store: ReviewPromptStore(), requester: SystemReviewRequester(),
          currentVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
            ?? "",
          onboardingDone: { settings.current.onboardingDone })
        return AppServices(
          places: places, editing: places, resolver: MapKitPositionResolver(),
          images: images, draw: draw, visits: visits, location: location, maps: maps,
          settings: settings, reminder: reminder,
          backup: makeBackupServices(
            store: store, places: places, settings: settings, launchedAt: launchedAt, v1: v1),
          review: review)
      },
      erase: { () throws(DataStoreError) in
        try StoreRecovery.erase(settings: settings, reminder: reminder)
      })
  }

  private static func makeBackupServices(
    store: DataStore, places: PlacesService, settings: SettingsStore, launchedAt: Date,
    v1: V1Detection
  ) -> BackupServices {
    let once = LaunchOnce()
    return BackupServices(
      exporter: BackupExporter(store: store, settings: settings),
      loader: BackupFileLoader(),
      importer: BackupImportWriter(
        writer: ImportStoreWriter(container: store.container), settings: settings,
        images: LiveImageRemover(keepsV1Images: { v1.hasV1Data() })),
      hasV1Data: { v1.hasV1Data() },
      afterReady: {
        // Once per launch, away from the main actor, after "Sortear" is ready (NFR9.48).
        guard once.take() else { return }
        let known = Set(((try? places.all()) ?? []).map(\.id))
        let keepsV1Images = v1.hasV1Data()
        Task.detached(priority: .background) {
          ExportStaging().sweepAll()
          // The v1 keeps its photos in the same folder, under its own ids: they stay.
          guard !keepsV1Images else { return }
          OrphanImageSweeper.sweep(
            directory: URL.applicationSupportDirectory
              .appendingPathComponent("RestaurantImages", isDirectory: true),
            knownIds: known, launchedAt: launchedAt)
        }
      })
  }
}

/// Lets a closure run its work once.
@MainActor
private final class LaunchOnce {
  private var taken = false

  func take() -> Bool {
    defer { taken = true }
    return !taken
  }
}

#if DEBUG
  /// Launch arguments for the interface tests, compiled only into debug builds:
  /// - `-ui-first-run-done`: marks the first opening and the v1 notice as seen.
  /// - `-ui-reset-first-run`: shows the first opening again.
  /// - `-ui-fake-v1-data`: makes the app believe the v1 data is there.
  @MainActor
  enum UITestSupport {
    private static var arguments: [String] { ProcessInfo.processInfo.arguments }

    static func apply(to settings: SettingsStore) {
      if arguments.contains("-ui-first-run-done") {
        settings.update {
          $0.onboardingDone = true
          $0.v1NoticeSeen = true
        }
      }
      if arguments.contains("-ui-reset-first-run") {
        settings.update {
          $0.onboardingDone = false
          $0.v1NoticeSeen = false
        }
      }
    }

    static func v1Detection() -> V1Detection? {
      guard arguments.contains("-ui-fake-v1-data") else { return nil }
      return V1Detection(probe: AlwaysV1Probe())
    }
  }

  private struct AlwaysV1Probe: V1Probing {
    func fileExists(at url: URL) throws -> Bool { true }
    func hasKey(_ key: String) throws -> Bool { true }
  }
#endif
