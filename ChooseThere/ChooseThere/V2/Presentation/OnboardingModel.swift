//
//  OnboardingModel.swift
//  ChooseThere V2
//
//  The first opening (city, then location) and the one-time notice about the v1
//  (BR24.2 to BR24.5).
//

import Foundation
import Observation

@MainActor
@Observable
final class OnboardingModel {
  var selectedCity: String
  private(set) var cityConfirmed = false
  /// Set on the way out, so a write that did not stick never keeps the person here.
  private(set) var isFinished = false
  private(set) var noticeDone = false

  @ObservationIgnored private let settings: any SettingsStoring
  @ObservationIgnored private let location: any LocationProviding
  @ObservationIgnored private let hasV1Data: () -> Bool
  @ObservationIgnored private var v1Found: Bool?

  init(
    settings: any SettingsStoring, location: any LocationProviding,
    hasV1Data: @escaping () -> Bool
  ) {
    self.settings = settings
    self.location = location
    self.hasV1Data = hasV1Data
    let stored = settings.current.city
    selectedCity = CityList.capitals.contains(stored) ? stored : CityList.defaultCity
  }

  var step: FirstRunStep {
    isFinished
      ? .done : FirstRunRules.step(settings: settings.current, cityConfirmed: cityConfirmed)
  }

  var isShowingFirstRun: Bool { step != .done }

  func confirmCity() {
    settings.update { $0.city = selectedCity }
    cityConfirmed = true
  }

  /// The only place that asks the system for the permission (BR24.2).
  func allowLocation() {
    location.requestPermission()
    finish()
  }

  func skipLocation() {
    finish()
  }

  private func finish() {
    settings.update { $0.onboardingDone = true }
    isFinished = true
  }

  // MARK: The v1 notice

  var showsV1Notice: Bool {
    let current = settings.current
    guard !noticeDone, current.onboardingDone, !current.v1NoticeSeen else { return false }
    if v1Found == nil { v1Found = hasV1Data() }
    return FirstRunRules.shouldShowV1Notice(settings: current, hasV1Data: v1Found ?? false)
  }

  /// Every way out of the notice, the sheet closing included.
  func noticeClosed() {
    noticeDone = true
    if !settings.current.v1NoticeSeen { settings.update { $0.v1NoticeSeen = true } }
  }
}
