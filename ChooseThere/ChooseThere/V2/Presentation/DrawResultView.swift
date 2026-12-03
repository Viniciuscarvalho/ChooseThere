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
  @ScaledMetric(relativeTo: .largeTitle) private var scaledHero: CGFloat = 68
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  /// The name is the heading the screen's focus starts on (F-06).
  @AccessibilityFocusState private var nameFocused: Bool

  /// Capped at accessibility sizes so a long name wraps instead of shrinking (F-04).
  private var heroSize: CGFloat {
    AccessibilityRules.heroSize(
      scaled: scaledHero, accessibility: dynamicTypeSize.isAccessibilitySize)
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Theme.Space.m) {
        Button(action: onClose) {
          Label("Voltar", systemImage: "chevron.left")
        }
        .buttonStyle(TextActionStyle(color: Theme.onAccent))
        .accessibilityIdentifier("result.back")

        if let data = model.imageData, let image = UIImage(data: data) {
          Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(maxWidth: .infinity, minHeight: 160, maxHeight: 220)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius))
            .accessibilityHidden(true)
            .accessibilityIdentifier("result.image")
        }
        let details = model.details
        Text(verbatim: details.sourceLine)
          .font(Theme.meta)
        Text(verbatim: details.name)
          .font(.system(size: heroSize, weight: .heavy))
          .tracking(-heroSize / 100)
          .accessibilityAddTraits(.isHeader)
          .accessibilityFocused($nameFocused)
          .accessibilityIdentifier("result.name")
        if let distance = details.distanceLine {
          Text(verbatim: distance)
            .font(Theme.meta)
        }
        LinksRow(links: details.links)
        if model.round.usedOwnListBecauseOffline {
          Text("Sem internet. Sorteamos da sua lista.")
            .font(Theme.meta)
            .accessibilityIdentifier("result.offlineNotice")
        }
        if let reason = model.reason {
          Text(reason)
            .accessibilityIdentifier("result.reason")
        }
        if let warning = model.warning {
          Text(warning)
            .font(Theme.meta)
            .accessibilityIdentifier("result.warning")
        }
        LeftOutView(model: model)
      }
      .foregroundStyle(Theme.onAccent)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(Theme.Space.margin)
    }
    .safeAreaInset(edge: .bottom) { actions }
    .background(Theme.accent.ignoresSafeArea())
    // One attempt per place; a new place of the round runs it again (BR21.1).
    .task(id: model.round.current.id) { await model.loadImage() }
    // Said once as the result shows, and the focus goes to the name (F-06).
    .onAppear {
      #if DEBUG
        TimeSignpost.end("sortear")
        TimeMarks.boraShown()
      #endif
      nameFocused = true
      AccessibilityNotification.Announcement(
        ResultAnnouncement.text(name: model.details.name)
      ).post()
    }
    #if DEBUG
      .overlay(alignment: .topLeading) { DebugTimesProbe() }
    #endif
    .alert(
      "Algo não deu certo",
      isPresented: Binding(get: { model.alert != nil }, set: { if !$0 { model.alert = nil } })
    ) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(model.alert ?? "")
    }
  }

  /// Re-draw, "Não hoje" and "Salvar" (BR14, BR15.1).
  private var roundActions: some View {
    let layout = AnyLayout(FlowLayout(spacing: Theme.Space.m))
    return layout {
      Button(
        model.redrawsLeft > 0 ? "Sortear de novo (\(model.redrawsLeft))" : "Sortear de novo"
      ) {
        Task { await model.redraw() }
      }
      .disabled(!model.canRedraw)
      .accessibilityLabel(
        model.redrawsLeft > 0
          ? "Sortear de novo, restam \(model.redrawsLeft)" : "Sortear de novo, sem sorteios restantes"
      )
      .accessibilityIdentifier("result.redraw")
      Button("Não hoje") {
        Task { await model.skipCurrent() }
      }
      .accessibilityHint("tira este lugar das opções desta rodada")
      .accessibilityIdentifier("result.notToday")
      if model.showsSave {
        Button(model.isSaved ? "Salvo" : "Salvar") { model.save() }
          .disabled(model.isSaved)
          .accessibilityLabel(model.isSaved ? "Salvo na sua lista" : "Salvar na sua lista")
          .accessibilityIdentifier("result.save")
      }
      if model.showsWantToGo {
        Button(model.isWantToGo ? "✓ Na lista Quero ir" : "Quero ir") { model.toggleWantToGo() }
          .accessibilityLabel(model.isWantToGo ? "Quero ir, marcado" : "Quero ir")
          .accessibilityHint(model.isWantToGo ? "toque para desmarcar" : "toque para marcar")
          .accessibilityAddTraits(model.isWantToGo ? .isSelected : [])
          .accessibilityIdentifier("result.wantToGo")
      }
    }
    .buttonStyle(TextActionStyle(color: Theme.onAccent))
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
        roundActions
        Button("Bora") {
          Task {
            #if DEBUG
              TimeSignpost.begin("bora")
            #endif
            await model.bora()
            #if DEBUG
              TimeSignpost.end("bora")
            #endif
          }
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
