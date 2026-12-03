//
//  AppSettingsView.swift
//  ChooseThere V2
//
//  The Settings: learning, repeat limit, city, Look Around and backup (BR24.13).
//

import SwiftUI

struct AppSettingsView: View {
  let model: SettingsModel
  let continuity: ContinuityModel
  @State private var runner: LookAroundRunner

  init(model: SettingsModel, continuity: ContinuityModel, services: AppServices) {
    self.model = model
    self.continuity = continuity
    _runner = State(
      initialValue: LookAroundRunner(places: services.places, images: services.images))
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Theme.Space.xl) {
        section(.learning) {
          Toggle(
            "Aprender com minhas avaliações",
            isOn: Binding(get: { model.learningEnabled }, set: { model.setLearning($0) })
          )
          .tint(Theme.accent)
          .frame(minHeight: Theme.target)
          .accessibilityIdentifier("settings.learning")
        }
        section(.repeatLimit) {
          Stepper(
            value: Binding(get: { model.repeatLimit }, set: { model.setRepeatLimit($0) }),
            in: SettingsModel.repeatLimits
          ) {
            Text(RepeatLimitText.sentence(model.repeatLimit))
              .accessibilityIdentifier("settings.repeatLimit.value")
          }
          .frame(minHeight: Theme.target)
          .accessibilityIdentifier("settings.repeatLimit")
        }
        section(.city) {
          NavigationLink {
            CityPickerView(
              selection: Binding(get: { model.city }, set: { model.setCity($0) }))
          } label: {
            HStack {
              Text(model.city).foregroundStyle(Theme.textPrimary)
              Spacer()
              Image(systemName: "chevron.right")
                .foregroundStyle(Theme.textSecondary)
                .accessibilityHidden(true)
            }
            .frame(minHeight: Theme.target)
            .contentShape(Rectangle())
          }
          .accessibilityIdentifier("settings.city")
        }
        section(.lookAround) { LookAroundSection(runner: runner) }
        section(.backup) {
          @Bindable var continuity = continuity
          BackupSection(model: model, pickerRequested: $continuity.pickerRequested)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(Theme.Space.margin)
    }
    .background(Theme.background)
    .navigationTitle("Ajustes")
    .navigationBarTitleDisplayMode(.inline)
  }

  private func section<Content: View>(
    _ section: SettingsSection, @ViewBuilder content: () -> Content
  ) -> some View {
    VStack(alignment: .leading, spacing: Theme.Space.s) {
      Text(section.title)
        .font(Theme.meta)
        .foregroundStyle(Theme.textSecondary)
        .accessibilityAddTraits(.isHeader)
      content()
    }
  }
}
