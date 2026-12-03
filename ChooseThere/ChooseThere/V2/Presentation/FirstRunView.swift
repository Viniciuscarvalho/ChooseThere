//
//  FirstRunView.swift
//  ChooseThere V2
//
//  The first opening: the city, then the location, one question per screen (BR24.2).
//

import SwiftUI

struct FirstRunView: View {
  let model: OnboardingModel
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    VStack(alignment: .leading, spacing: Theme.Space.l) {
      switch model.step {
      case .city, .done:
        cityScreen
      case .location:
        locationScreen
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(Theme.background)
    .animation(reduceMotion ? nil : .easeInOut, value: model.cityConfirmed)
    .interactiveDismissDisabled()
  }

  private var cityScreen: some View {
    @Bindable var model = model
    return VStack(alignment: .leading, spacing: Theme.Space.m) {
      Text("Em qual cidade você está?")
        .font(Theme.board)
        .foregroundStyle(Theme.textPrimary)
        .padding(.horizontal, Theme.Space.margin)
        .padding(.top, Theme.Space.xl)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("firstRun.cityTitle")
      CityPickerView(selection: $model.selectedCity)
      Button("Continuar") { model.confirmCity() }
        .buttonStyle(CapsuleActionStyle())
        .padding(.horizontal, Theme.Space.margin)
        .padding(.bottom, Theme.Space.m)
        .accessibilityIdentifier("firstRun.continue")
    }
  }

  private var locationScreen: some View {
    VStack(alignment: .leading, spacing: Theme.Space.l) {
      Text("Usar sua localização?")
        .font(Theme.board)
        .foregroundStyle(Theme.textPrimary)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("firstRun.locationTitle")
      Text("Ela ajuda a achar lugares perto de você e a calcular o tempo até lá. Você pode mudar isso depois nos Ajustes do iPhone.")
        .foregroundStyle(Theme.textSecondary)
      Spacer()
      Button("Permitir") { model.allowLocation() }
        .buttonStyle(CapsuleActionStyle())
        .accessibilityIdentifier("firstRun.allow")
      Button("Agora não") { model.skipLocation() }
        .buttonStyle(TextActionStyle())
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("firstRun.skip")
    }
    .padding(Theme.Space.margin)
    .padding(.top, Theme.Space.xl)
  }
}
