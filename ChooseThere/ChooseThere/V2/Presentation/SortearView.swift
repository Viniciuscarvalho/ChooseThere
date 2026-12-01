//
//  SortearView.swift
//  ChooseThere V2
//
//  Choosing: fixed context, the candidate board, the cravings and "Sortear".
//

import SwiftUI
import UIKit

struct SortearView: View {
  private let services: AppServices
  @State private var model: SortearModel
  @State private var headerHeight: CGFloat = 0
  @State private var footerHeight: CGFloat = 0
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @ScaledMetric(relativeTo: .largeTitle) private var lineHeight: CGFloat = 41

  init(services: AppServices) {
    self.services = services
    _model = State(
      initialValue: SortearModel(
        places: services.places, draw: services.draw, location: services.location,
        settings: services.settings))
  }

  var body: some View {
    GeometryReader { proxy in
      ScrollView {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
          Text("Minha lista · \(distanceLabel) · Normal")
            .font(Theme.meta)
            .foregroundStyle(Theme.textSecondary)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { headerHeight = $0 }
          content(in: proxy.size)
          VStack(alignment: .leading, spacing: Theme.Space.m) {
            CravingWords(model: model)
            if let notice = model.locationNotice {
              Text(notice)
                .font(Theme.meta)
                .foregroundStyle(Theme.textSecondary)
            }
          }
          .onGeometryChange(for: CGFloat.self, of: \.size.height) { footerHeight = $0 }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.margin)
      }
    }
    .safeAreaInset(edge: .bottom) { actionBar }
    .background(Theme.background)
    .task { await model.start() }
    .onChange(of: model.load) {
      if model.load == .ready { LaunchSignpost.end() }
    }
    .onChange(of: scenePhase) { old, new in
      if old == .background || new == .active {
        Task { await model.refreshLocation() }
      }
    }
    .onChange(of: services.location.authorization) {
      Task { await model.refreshLocation() }
    }
    .fullScreenCover(item: round) { round in
      DrawFlowView(
        round: round, order: model.candidates.map(\.id), services: services,
        onClose: model.finishRound)
    }
  }

  private var round: Binding<DrawRound?> {
    Binding(get: { model.round }, set: { if $0 == nil { model.finishRound() } })
  }

  private var distanceLabel: String {
    switch model.distance {
    case .km1: "até 1 km"
    case .km3: "até 3 km"
    case .km10: "até 10 km"
    case .any: "qualquer distância"
    }
  }

  @ViewBuilder
  private func content(in size: CGSize) -> some View {
    switch model.load {
    case .loading:
      ProgressView("Carregando os lugares…")
        .frame(maxWidth: .infinity, minHeight: lineHeight * 3)
    case .failed:
      VStack(alignment: .leading, spacing: Theme.Space.m) {
        Text(model.error ?? "Não deu para carregar os lugares.")
          .foregroundStyle(Theme.textPrimary)
        Button("Tentar de novo") {
          Task { await model.start() }
        }
        .buttonStyle(TextActionStyle())
        .accessibilityIdentifier("sortear.retry")
      }
    case .ready:
      CandidateBoard(
        candidates: model.candidates, lines: boardLines(in: size.height),
        width: size.width - 2 * Theme.Space.margin)
    }
  }

  /// The board takes the height left over; at accessibility sizes it shows three names.
  private func boardLines(in height: CGFloat) -> Int {
    guard !dynamicTypeSize.isAccessibilitySize else { return BoardLayout.minimumNames }
    let taken = headerHeight + footerHeight + 4 * Theme.Space.l + lineHeight
    return max(BoardLayout.minimumNames, Int((height - taken) / (lineHeight + Theme.Space.xs)))
  }

  private var actionBar: some View {
    VStack(spacing: Theme.Space.s) {
      if let message = model.emptyReason ?? (model.load == .ready ? model.error : nil) {
        Text(message)
          .font(Theme.meta)
          .foregroundStyle(Theme.textSecondary)
          .multilineTextAlignment(.center)
          .accessibilityIdentifier("sortear.reason")
      }
      Button("Sortear") {
        Task { await model.draw() }
      }
      .buttonStyle(CapsuleActionStyle())
      .disabled(!model.canDraw)
      .accessibilityIdentifier("sortear.draw")
    }
    .padding(.horizontal, Theme.Space.margin)
    .padding(.vertical, Theme.Space.m)
    .background(Theme.background)
  }
}

/// Real candidate names; not tappable.
struct CandidateBoard: View {
  let candidates: [SavedPlace]
  let lines: Int
  let width: CGFloat
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    let shown = BoardLayout.visible(candidates, lines: lines, linesFor: linesNeeded)
    VStack(alignment: .leading, spacing: Theme.Space.xs) {
      Text(countLabel)
        .font(Theme.meta)
        .foregroundStyle(Theme.textSecondary)
      ForEach(shown) { place in
        Text(place.name)
          .font(Theme.board)
          .tracking(Theme.nameTracking)
          .foregroundStyle(Theme.textPrimary)
          .lineLimit(2)
          .transition(.opacity)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: shown.map(\.id))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(countLabel)
    .accessibilityIdentifier("sortear.board")
    .accessibilityAction(named: "Ouvir os lugares") {
      AccessibilityNotification.Announcement(candidates.map(\.name).joined(separator: ", "))
        .post()
    }
  }

  private var countLabel: String {
    candidates.count == 1 ? "1 lugar na disputa" : "\(candidates.count) lugares na disputa"
  }

  private func linesNeeded(_ place: SavedPlace) -> Int {
    let size = UIFont.preferredFont(forTextStyle: .largeTitle).pointSize
    let font = UIFont.systemFont(ofSize: size, weight: .heavy)
    return (place.name as NSString).size(withAttributes: [.font: font]).width > width ? 2 : 1
  }
}

/// Cravings as words: a tap goes neutral, included, avoided. Marked with a sign and a
/// stroke, never by color alone (BR2.3).
struct CravingWords: View {
  let model: SortearModel
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    let layout =
      dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s))
      : AnyLayout(FlowLayout(spacing: Theme.Space.m))
    layout {
      ForEach(model.visibleCravings) { cuisine in
        word(cuisine, state: model.state(of: cuisine))
      }
      if !model.showsMore {
        Button("Mais") { model.showsMore = true }
          .buttonStyle(TextActionStyle())
          .accessibilityIdentifier("sortear.more")
      }
    }
    .sensoryFeedback(.impact(weight: .light), trigger: model.marks)
  }

  private func word(_ cuisine: Cuisine, state: CravingState) -> some View {
    Button {
      model.toggle(cuisine)
    } label: {
      Text(sign(state) + cuisine.displayName)
        .font(Theme.meta)
        .strikethrough(state == .excluded)
        .foregroundStyle(state == .excluded ? Theme.textSecondary : Theme.textPrimary)
        .overlay(alignment: .bottom) {
          if state == .included {
            Rectangle().fill(Theme.accent).frame(height: 3).offset(y: Theme.Space.xs)
          }
        }
        .frame(minWidth: Theme.target, minHeight: Theme.target)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(cuisine.displayName)
    .accessibilityValue(spoken(state))
    .accessibilityHint("toque para mudar")
    .accessibilityIdentifier("sortear.craving.\(cuisine.rawValue)")
  }

  private func sign(_ state: CravingState) -> String {
    switch state {
    case .neutral: ""
    case .included: "✓ "
    case .excluded: "⊘ "
    }
  }

  private func spoken(_ state: CravingState) -> String {
    switch state {
    case .neutral: "neutra"
    case .included: "incluída"
    case .excluded: "evitada"
    }
  }
}
