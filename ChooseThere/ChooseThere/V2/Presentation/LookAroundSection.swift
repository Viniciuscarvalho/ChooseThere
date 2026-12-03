//
//  LookAroundSection.swift
//  ChooseThere V2
//
//  "Buscar imagens agora": Look Around for the places without an image (BR24.14).
//

import SwiftUI

struct LookAroundSection: View {
  let runner: LookAroundRunner

  var body: some View {
    VStack(alignment: .leading, spacing: Theme.Space.s) {
      if runner.isRunning {
        Text(runner.progressLine ?? "")
          .font(Theme.meta)
          .foregroundStyle(Theme.textSecondary)
          .accessibilityIdentifier("settings.lookAround.progress")
        Button("Cancelar") { runner.cancel() }
          .buttonStyle(TextActionStyle())
          .accessibilityIdentifier("settings.lookAround.cancel")
      } else {
        Button("Buscar imagens agora") { runner.start() }
          .buttonStyle(TextActionStyle())
          .accessibilityIdentifier("settings.lookAround.start")
      }
      if let message = runner.message {
        Text(message)
          .font(Theme.meta)
          .foregroundStyle(Theme.textSecondary)
          .accessibilityIdentifier("settings.lookAround.message")
      }
    }
    .onChange(of: runner.progressLine) {
      if runner.isRunning, let line = runner.progressLine {
        AccessibilityNotification.Announcement(line).post()
      }
    }
    .onChange(of: runner.message) {
      if let message = runner.message { AccessibilityNotification.Announcement(message).post() }
    }
  }
}
