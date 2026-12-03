//
//  BackupSection.swift
//  ChooseThere V2
//
//  "Exportar backup" and "Importar backup" (BR24.5, BR24.6).
//

import SwiftUI
import UniformTypeIdentifiers

struct BackupSection: View {
  let model: SettingsModel
  @Binding var pickerRequested: Bool
  @State private var picking = false

  var body: some View {
    VStack(alignment: .leading, spacing: Theme.Space.s) {
      Button("Exportar backup") { model.requestExport() }
        .buttonStyle(TextActionStyle())
        .disabled(model.isBusy)
        .accessibilityIdentifier("settings.backup.export")
      Button("Importar backup") { picking = true }
        .buttonStyle(TextActionStyle())
        .disabled(!model.canStartImport)
        .accessibilityIdentifier("settings.backup.import")
      if case .failed(let message) = model.exportState {
        Text(message)
          .font(Theme.meta)
          .foregroundStyle(Theme.textSecondary)
          .announcing(message)
          .accessibilityIdentifier("settings.backup.error")
      }
    }
    .alert("Exportar backup", isPresented: warning) {
      Button("Continuar") { model.confirmExport() }
      Button("Cancelar", role: .cancel) { model.cancelExport() }
    } message: {
      Text(SettingsModel.photosWarning)
    }
    .sheet(isPresented: sharing, onDismiss: { model.finishExport() }) {
      if case .ready(let url) = model.exportState {
        ShareSheet(url: url) { model.finishExport() }.ignoresSafeArea()
      }
    }
    .fileImporter(isPresented: $picking, allowedContentTypes: [.json]) { result in
      guard case .success(let url) = result else { return }
      Task { await model.importer.start(url: url) }
    }
    .sheet(isPresented: importing) {
      ImportSheet(model: model.importer) {}
    }
    .onChange(of: pickerRequested, initial: true) {
      if pickerRequested {
        pickerRequested = false
        picking = true
      }
    }
    .onChange(of: model.exportState) {
      if case .failed(let message) = model.exportState {
        AccessibilityNotification.Announcement(message).post()
      }
    }
  }

  /// The buttons of the alert own the transitions: the binding only reads the state, so the
  /// alert closing never takes the state away before "Continuar" has acted on it.
  private var warning: Binding<Bool> {
    Binding(get: { model.exportState == .confirmingPhotos }, set: { _ in })
  }

  private var sharing: Binding<Bool> {
    Binding(
      get: {
        if case .ready = model.exportState { return true }
        return false
      },
      set: { if !$0 { model.finishExport() } })
  }

  private var importing: Binding<Bool> {
    Binding(
      get: { model.importer.state != .idle },
      set: { if !$0 { model.importer.reset() } })
  }
}
