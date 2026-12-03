//
//  DuoFlowView.swift
//  ChooseThere V2
//
//  The full screen of the two-person mode: a turn for each person, the handoff between
//  them, the answer when nothing comes out and the usual result (BR23.2 to BR23.7).
//

import SwiftUI

struct DuoFlowView: View {
  let model: DuoModel
  let services: AppServices
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    ZStack {
      Theme.background.ignoresSafeArea()
      // The marks stay in the model, so swapping the content for the cover loses nothing.
      if model.isCovered(scenePhase: scenePhase) {
        DuoPrivacyCover()
      } else {
        content
          .transition(.opacity)
      }
    }
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: model.turn)
    // The only way out of the turns is "Cancelar" (BR23.2): the system may close the cover
    // only at the result, and the VoiceOver escape gesture says so instead of staying silent.
    .interactiveDismissDisabled(!model.allowsSystemDismiss)
    .accessibilityAction(.escape) {
      if let message = model.escape() {
        AccessibilityNotification.Announcement(message).post()
      }
    }
  }

  @ViewBuilder
  private var content: some View {
    switch model.turn {
    case .first, .second:
      DuoTurnView(model: model)
    case .handoff:
      DuoHandoffView(model: model)
    case .result:
      result
    }
  }

  @ViewBuilder
  private var result: some View {
    switch model.outcome {
    case .round(let round):
      DrawFlowView(
        round: round, order: round.candidates.map(\.id), services: services,
        onClose: model.close
      )
      .id(round.id)
    case .noCommonCraving(let text), .noPlace(let text), .failed(let text):
      DuoNoMatchView(model: model, text: text)
    case .emptyState(let state):
      DuoNoMatchView(model: model, text: state.message)
    case nil:
      Theme.background
    }
  }
}

/// One person's turn: cravings and vetoes, and how many places are in the running with
/// them (BR23.2). It never shows anything of the other person.
struct DuoTurnView: View {
  let model: DuoModel

  private struct CounterKey: Equatable {
    var turn: DuoTurn
    var states: [Cuisine: CravingState]
  }

  var body: some View {
    let isFirst = model.turn == .first
    ScrollView {
      VStack(alignment: .leading, spacing: Theme.Space.l) {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
          Text(isFirst ? "Primeira pessoa" : "Segunda pessoa")
            .font(Theme.board)
            .foregroundStyle(Theme.textPrimary)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("duo.turn.title")
          Text("Marque as vontades e os vetos. Toque de novo para mudar.")
            .font(Theme.meta)
            .foregroundStyle(Theme.textSecondary)
          if let label = model.counterLabel {
            counter(label)
          }
        }
        CravingWords(model: model, idPrefix: "duo")
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(Theme.Space.margin)
    }
    .safeAreaInset(edge: .bottom) { actions(isFirst: isFirst) }
    .task(id: CounterKey(turn: model.turn, states: model.cravingStates)) {
      await model.refreshCounter()
    }
  }

  /// The number and the names of the places in the running with this turn's marks only;
  /// not tappable (BR23.2).
  private func counter(_ label: String) -> some View {
    VStack(alignment: .leading, spacing: Theme.Space.xs) {
      Text(label)
        .font(Theme.meta)
        .foregroundStyle(Theme.textSecondary)
      ForEach(Array(model.counterNames.enumerated()), id: \.offset) { _, name in
        Text(name)
          .font(Theme.meta)
          .foregroundStyle(Theme.textPrimary)
          .lineLimit(1)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      model.counterNames.isEmpty ? label : "\(label): \(model.counterNames.joined(separator: ", "))"
    )
    .accessibilityAddTraits(.isStaticText)
    .announcing(label, announcesFirst: false)
    .accessibilityIdentifier("duo.counter")
  }

  private func actions(isFirst: Bool) -> some View {
    VStack(spacing: Theme.Space.s) {
      if isFirst {
        Button("Pronto, passar") { model.finishFirstTurn() }
          .buttonStyle(CapsuleActionStyle())
          .accessibilityIdentifier("duo.done")
      } else {
        Button(model.isDrawing ? "Sorteando…" : "Sortear a dois") {
          Task { await model.drawTogether() }
        }
        .buttonStyle(CapsuleActionStyle())
        .disabled(model.isDrawing)
        .accessibilityIdentifier("duo.draw")
      }
      Button("Cancelar") { model.cancel() }
        .buttonStyle(TextActionStyle())
        .accessibilityIdentifier("duo.cancel")
    }
    .padding(.horizontal, Theme.Space.margin)
    .padding(.vertical, Theme.Space.m)
    .background(Theme.background)
  }
}

/// "Passe o celular": no marks, no number, no names (BR23.2).
struct DuoHandoffView: View {
  let model: DuoModel
  @AccessibilityFocusState private var focused: Bool

  var body: some View {
    let toFirst = model.handoffTarget == .first
    VStack(alignment: .leading, spacing: Theme.Space.l) {
      Spacer()
      Label {
        Text("Passe o celular")
          .font(Theme.board)
          .foregroundStyle(Theme.textPrimary)
          .accessibilityAddTraits(.isHeader)
      } icon: {
        Image(systemName: "iphone.gen3.radiowaves.left.and.right")
          .font(Theme.board)
          .foregroundStyle(Theme.accent)
      }
      .accessibilityIdentifier("duo.handoff.title")
      Text("A próxima pessoa marca sem ver as escolhas de antes.")
        .font(Theme.meta)
        .foregroundStyle(Theme.textSecondary)
      Spacer()
      Button(toFirst ? "Sou a primeira pessoa" : "Sou a segunda pessoa") { model.passPhone() }
        .buttonStyle(CapsuleActionStyle())
        .accessibilityFocused($focused)
        .accessibilityIdentifier("duo.handoff.continue")
      Button("Cancelar") { model.cancel() }
        .buttonStyle(TextActionStyle())
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("duo.cancel")
    }
    .padding(Theme.Space.margin)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .onAppear {
      AccessibilityNotification.Announcement("Passe o celular").post()
      focused = true
    }
  }
}

/// What to loosen, in fixed words, with the way out (BR23.5). It never names a cuisine
/// or a person.
struct DuoNoMatchView: View {
  let model: DuoModel
  let text: String
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    // At accessibility sizes the text and its actions scroll rather than shrink (F-05).
    if dynamicTypeSize.isAccessibilitySize {
      ScrollView { content }
    } else {
      content
    }
  }

  private var content: some View {
    VStack(alignment: .leading, spacing: Theme.Space.l) {
      Spacer()
      Text(text)
        .font(Theme.board)
        .foregroundStyle(Theme.textPrimary)
        .accessibilityIdentifier("duo.noMatch.text")
      Spacer()
      if model.canRetry {
        Button(model.isDrawing ? "Sorteando…" : "Tentar de novo") {
          Task { await model.retryDraw() }
        }
        .disabled(model.isDrawing)
        .buttonStyle(TextActionStyle())
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("duo.retry")
      }
      Button("Recomeçar") { model.restart() }
        .buttonStyle(CapsuleActionStyle())
        .accessibilityIdentifier("duo.restart")
      Button("Cancelar") { model.cancel() }
        .buttonStyle(TextActionStyle())
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("duo.cancel")
    }
    .padding(Theme.Space.margin)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
  }
}

/// Neutral: no marks, number or names, for when the app is not active (BR23.7).
struct DuoPrivacyCover: View {
  var body: some View {
    ZStack {
      Theme.background.ignoresSafeArea()
      Image(systemName: "lock.fill")
        .font(Theme.board)
        .foregroundStyle(Theme.textSecondary)
        .accessibilityLabel("Escolhas escondidas")
    }
    .accessibilityIdentifier("duo.cover")
  }
}
