//
//  ImportSheet.swift
//  ChooseThere V2
//
//  Reading the file, choosing replace or merge and reading the result (BR24.6, BR24.7).
//

import SwiftUI

struct ImportSheet: View {
  let model: ImportModel
  let onClose: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: Theme.Space.l) {
      Image(systemName: model.symbol)
        .font(Theme.board)
        .foregroundStyle(Theme.accent)
        .accessibilityHidden(true)
      Text(model.message)
        .font(Theme.action)
        .foregroundStyle(Theme.textPrimary)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("import.message")
      if let detail = model.detail {
        Text(detail)
          .foregroundStyle(Theme.textSecondary)
          .accessibilityIdentifier("import.detail")
      }
      if model.isBusy { ProgressView().accessibilityIdentifier("import.progress") }
      Spacer()
      buttons
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(Theme.Space.margin)
    .background(Theme.background)
    .interactiveDismissDisabled(model.isBusy)
    .presentationDetents([.medium, .large])
    .onChange(of: model.message) {
      AccessibilityNotification.Announcement(model.message).post()
    }
    .alert("Substituir tudo?", isPresented: confirmingReplace) {
      Button("Substituir", role: .destructive) { Task { await model.confirmReplace() } }
      Button("Cancelar", role: .cancel) { model.cancelReplace() }
    } message: {
      Text("Seus lugares, visitas e o Bora de agora serão trocados pelos do arquivo. Isso não pode ser desfeito.")
    }
  }

  /// The buttons of the alert own the transitions; the binding only reads the state, so the
  /// alert closing never takes it away before "Substituir" has acted on it.
  private var confirmingReplace: Binding<Bool> {
    Binding(
      get: {
        if case .confirmingReplace = model.state { return true }
        return false
      },
      set: { _ in })
  }

  @ViewBuilder
  private var buttons: some View {
    switch model.state {
    case .ready, .confirmingReplace:
      Button("Mesclar") { Task { await model.merge() } }
        .buttonStyle(CapsuleActionStyle())
        .accessibilityIdentifier("import.merge")
      Button("Substituir", role: .destructive) { model.chooseReplace() }
        .buttonStyle(TextActionStyle(color: Theme.textPrimary))
        .accessibilityIdentifier("import.replace")
      Button("Cancelar") {
        model.cancel()
        onClose()
      }
      .buttonStyle(TextActionStyle())
      .accessibilityIdentifier("import.cancel")
    case .interrupted:
      Button("Tentar de novo") { Task { await model.retry() } }
        .buttonStyle(CapsuleActionStyle())
        .accessibilityIdentifier("import.retry")
      closeButton
    case .done, .failed:
      closeButton
    case .idle, .validating, .importing:
      EmptyView()
    }
  }

  private var closeButton: some View {
    Button("Fechar") {
      model.reset()
      onClose()
    }
    .buttonStyle(TextActionStyle())
    .frame(maxWidth: .infinity)
    .accessibilityIdentifier("import.close")
  }
}
