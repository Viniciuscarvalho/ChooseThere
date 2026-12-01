//
//  DrawResultView.swift
//  ChooseThere V2
//
//  The drawn place on a full accent background, with "Bora" (BR3.4, BR4.1).
//

import SwiftUI

struct DrawResultView: View {
  @Bindable var model: ResultModel
  let onClose: () -> Void
  @ScaledMetric(relativeTo: .largeTitle) private var heroSize: CGFloat = 68

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Theme.Space.m) {
        Button(action: onClose) {
          Label("Voltar", systemImage: "chevron.left")
        }
        .buttonStyle(TextActionStyle(color: Theme.onAccent))
        .accessibilityIdentifier("result.back")

        let details = model.details
        Text(details.sourceLine)
          .font(Theme.meta)
        Text(details.name)
          .font(.system(size: heroSize, weight: .heavy))
          .tracking(-heroSize / 100)
          .minimumScaleFactor(0.5)
          .accessibilityAddTraits(.isHeader)
          .accessibilityIdentifier("result.name")
        if let distance = details.distanceLine {
          Text(distance)
            .font(Theme.meta)
        }
        if let reason = model.reason {
          Text(reason)
            .accessibilityIdentifier("result.reason")
        }
      }
      .foregroundStyle(Theme.onAccent)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(Theme.Space.margin)
    }
    .safeAreaInset(edge: .bottom) { actions }
    .background(Theme.accent.ignoresSafeArea())
    .alert(
      "Algo não deu certo",
      isPresented: Binding(get: { model.alert != nil }, set: { if !$0 { model.alert = nil } })
    ) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(model.alert ?? "")
    }
  }

  private var actions: some View {
    VStack(spacing: Theme.Space.s) {
      if model.boraDone {
        Text("Bora registrado. Depois conte como foi.")
          .font(Theme.meta)
          .foregroundStyle(Theme.onAccent)
          .multilineTextAlignment(.center)
          .accessibilityIdentifier("result.registered")
        Button("Abrir no Mapas") {
          Task { await model.openAgain() }
        }
        .buttonStyle(CapsuleActionStyle(fill: Theme.onAccent, text: Theme.accent))
        .accessibilityIdentifier("result.openMaps")
        Button("Concluir", action: onClose)
          .buttonStyle(TextActionStyle(color: Theme.onAccent))
          .accessibilityIdentifier("result.done")
      } else {
        Button("Bora") {
          Task { await model.bora() }
        }
        .buttonStyle(CapsuleActionStyle(fill: Theme.onAccent, text: Theme.accent))
        .accessibilityIdentifier("result.bora")
      }
    }
    .padding(.horizontal, Theme.Space.margin)
    .padding(.vertical, Theme.Space.m)
    .background(Theme.accent)
  }
}
