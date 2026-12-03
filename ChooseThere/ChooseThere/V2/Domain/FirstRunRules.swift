//
//  FirstRunRules.swift
//  ChooseThere V2
//
//  The first opening and the one-time notice about the v1 (BR24.2, BR24.3, BR24.4).
//

import Foundation

nonisolated enum FirstRunStep: Equatable, Sendable {
  case city, location, done
}

nonisolated enum FirstRunRules {
  /// One question per screen: the city, then the location, then the app. Once
  /// `onboardingDone` is saved it never comes back.
  static func step(settings: AppSettings, cityConfirmed: Bool) -> FirstRunStep {
    if settings.onboardingDone { return .done }
    return cityConfirmed ? .location : .city
  }

  /// Only with data of the v1 on the device, after the first run, and once.
  static func shouldShowV1Notice(settings: AppSettings, hasV1Data: Bool) -> Bool {
    hasV1Data && settings.onboardingDone && !settings.v1NoticeSeen
  }
}

/// The cities the v2 offers: the 27 capitals, ported by value from the v1 list. The city is
/// not optional here, so "Qualquer lugar" is not offered.
nonisolated enum CityList {
  static let defaultCity = "São Paulo"

  static let capitals = [
    "Rio Branco", "Maceió", "Macapá", "Manaus", "Salvador", "Fortaleza", "Brasília", "Vitória",
    "Goiânia", "São Luís", "Cuiabá", "Campo Grande", "Belo Horizonte", "Belém", "João Pessoa",
    "Curitiba", "Recife", "Teresina", "Rio de Janeiro", "Natal", "Porto Alegre", "Porto Velho",
    "Boa Vista", "Florianópolis", "São Paulo", "Aracaju", "Palmas",
  ]
}
