//
//  AppModel.swift
//  ChooseThere V2
//
//  Opens the services, or keeps the recovery screen up until they open (BR1.3).
//

import Observation

/// The service boundaries the screens talk to (contracts C1 to C3).
struct AppServices {
  var places: any PlacesProviding
  var draw: any DrawServing
  var visits: any VisitRecording
  var location: any LocationProviding
  var maps: any MapsOpening
  var settings: any SettingsStoring
}

@MainActor
@Observable
final class AppModel {
  private(set) var services: AppServices?
  private(set) var needsRecovery = false
  private(set) var error: String?

  @ObservationIgnored private let openServices: () throws(DataStoreError) -> AppServices
  @ObservationIgnored private let erase: () throws(DataStoreError) -> Void

  init(
    open: @escaping () throws(DataStoreError) -> AppServices,
    erase: @escaping () throws(DataStoreError) -> Void
  ) {
    openServices = open
    self.erase = erase
  }

  func open() {
    guard services == nil else { return }
    do throws(DataStoreError) {
      services = try openServices()
      needsRecovery = false
      error = nil
    } catch {
      needsRecovery = true
    }
  }

  func retry() {
    open()
    if needsRecovery {
      error = "Ainda não deu para abrir seus dados."
    }
  }

  /// Removes only the v2 data; the screen asks for confirmation before calling this.
  func eraseAndRestart() {
    services = nil
    do throws(DataStoreError) {
      try erase()
    } catch {
      self.error = "Não deu para apagar os dados. Tente de novo."
      return
    }
    error = nil
    retry()
  }
}
