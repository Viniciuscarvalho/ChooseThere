//
//  SettingsStore.swift
//  ChooseThere V2
//
//  Preferences under new `v2.*` keys; the v1 keys are never read.
//

import Foundation

@MainActor
final class SettingsStore: SettingsStoring {
  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  /// An absent or unknown value reads as the default.
  var current: AppSettings {
    var settings = AppSettings()
    if let city = defaults.string(forKey: "v2.city"), !city.isEmpty { settings.city = city }
    if let value = value(PlaceSource.self, "v2.lastSource") { settings.lastSource = value }
    if let value = value(DistanceLimit.self, "v2.lastDistance") { settings.lastDistance = value }
    if let value = value(CompanyMode.self, "v2.lastCompany") { settings.lastCompany = value }
    if let value = defaults.object(forKey: "v2.learningEnabled") as? Bool {
      settings.learningEnabled = value
    }
    if let value = defaults.object(forKey: "v2.repeatLimit") as? Int, (0...50).contains(value) {
      settings.repeatLimit = value
    }
    settings.onboardingDone = defaults.bool(forKey: "v2.onboardingDone")
    settings.v1NoticeSeen = defaults.bool(forKey: "v2.v1NoticeSeen")
    settings.catalogLoaded = defaults.bool(forKey: "v2.catalogLoaded")
    return settings
  }

  func update(_ change: (inout AppSettings) -> Void) {
    var settings = current
    change(&settings)
    defaults.set(settings.city, forKey: "v2.city")
    defaults.set(settings.lastSource.rawValue, forKey: "v2.lastSource")
    defaults.set(settings.lastDistance.rawValue, forKey: "v2.lastDistance")
    defaults.set(settings.lastCompany.rawValue, forKey: "v2.lastCompany")
    defaults.set(settings.learningEnabled, forKey: "v2.learningEnabled")
    defaults.set(settings.repeatLimit, forKey: "v2.repeatLimit")
    defaults.set(settings.onboardingDone, forKey: "v2.onboardingDone")
    defaults.set(settings.v1NoticeSeen, forKey: "v2.v1NoticeSeen")
    defaults.set(settings.catalogLoaded, forKey: "v2.catalogLoaded")
  }

  private func value<Value: RawRepresentable<String>>(_: Value.Type, _ key: String) -> Value? {
    defaults.string(forKey: key).flatMap(Value.init(rawValue:))
  }
}
