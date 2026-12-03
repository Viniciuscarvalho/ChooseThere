//
//  DrawFlowView.swift
//  ChooseThere V2
//
//  The full screen of a round: the drawing animation, then the result (BR3.2, BR3.4).
//

import SwiftUI

struct DrawFlowView: View {
  private let round: DrawRound
  private let names: [DrawCandidate]
  private let onClose: () -> Void
  @State private var result: ResultModel
  @State private var revealed = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.scenePhase) private var scenePhase

  /// - Parameter order: the candidate ids in the order the board shows them.
  init(round: DrawRound, order: [String], services: AppServices, onClose: @escaping () -> Void) {
    self.round = round
    self.onClose = onClose
    let position = Dictionary(
      order.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { first, _ in first })
    names = DrawAnimation.names(
      from: round.candidates.sorted { position[$0.id, default: .max] < position[$1.id, default: .max] },
      winner: round.current)
    _result = State(
      initialValue: ResultModel(
        round: round, visits: services.visits, location: services.location, draw: services.draw,
        maps: services.maps, reminder: services.reminder, places: services.places,
        editing: services.editing, images: services.images))
  }

  var body: some View {
    ZStack {
      Theme.background.ignoresSafeArea()
      if revealed {
        DrawResultView(model: result, onClose: onClose)
          .transition(.opacity)
      } else if !reduceMotion {
        DrawingView(
          names: names, winnerId: round.current.id, total: round.candidates.count,
          onFinish: reveal
        )
        .transition(.opacity)
      }
    }
    .sensoryFeedback(.success, trigger: revealed)
    .task {
      result.requestTravel()
      if reduceMotion { reveal() }
    }
    // Interrupted: show the place already chosen.
    .onChange(of: scenePhase) {
      if scenePhase != .active { reveal() }
    }
    .onDisappear { result.leave() }
  }

  private func reveal() {
    guard !revealed else { return }
    result.show()
    withAnimation(DrawAnimation.curve(reduceMotion: reduceMotion)) {
      revealed = true
    }
  }
}

/// Losing names are struck, slower and slower, until one is left. A tap skips.
private struct DrawingView: View {
  let names: [DrawCandidate]
  let winnerId: String
  let total: Int
  let onFinish: () -> Void
  @State private var struck: Set<String> = []
  @State private var highlighted = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Theme.Space.s) {
        Text(DrawAnimation.header(total: total))
          .font(Theme.meta)
          .foregroundStyle(Theme.textSecondary)
        ForEach(names) { place in
          Text(place.name)
            .font(Theme.board)
            .tracking(Theme.nameTracking)
            .lineLimit(
              AccessibilityRules.lineLimit(
                normal: 2, accessibility: dynamicTypeSize.isAccessibilitySize)
            )
            .strikethrough(struck.contains(place.id))
            .foregroundStyle(
              highlighted && place.id == winnerId ? Theme.accent : Theme.textPrimary
            )
            .opacity(struck.contains(place.id) ? 0.35 : 1)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(Theme.Space.margin)
    }
    .contentShape(Rectangle())
    .onTapGesture(perform: onFinish)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(DrawAnimation.header(total: total))
    .accessibilityAddTraits(.isButton)
    .accessibilityHint("toque para ver o resultado")
    .accessibilityAction { onFinish() }
    .accessibilityIdentifier("draw.animation")
    .sensoryFeedback(.impact(weight: .medium), trigger: struck.count)
    .task { await run() }
  }

  private func run() async {
    let losers = names.filter { $0.id != winnerId }.shuffled()
    var elapsed = 0.0
    do {
      for (place, time) in zip(losers, DrawAnimation.strikeTimes(count: losers.count)) {
        try await Task.sleep(for: .seconds(time - elapsed))
        elapsed = time
        withAnimation(DrawAnimation.quick(reduceMotion: reduceMotion, duration: 0.12)) {
          _ = struck.insert(place.id)
        }
      }
      try await Task.sleep(for: .seconds(DrawAnimation.winner - elapsed))
      withAnimation(DrawAnimation.quick(reduceMotion: reduceMotion, duration: 0.15)) {
        highlighted = true
      }
      try await Task.sleep(for: .seconds(DrawAnimation.result - DrawAnimation.winner))
    } catch {
      return  // Cancelled: the screen is already leaving.
    }
    onFinish()
  }
}
