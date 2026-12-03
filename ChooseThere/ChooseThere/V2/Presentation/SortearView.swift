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
  private let router: ReminderRouter
  private let onSettings: (() -> Void)?
  @State private var model: SortearModel
  @State private var headerHeight: CGFloat = 0
  @State private var footerHeight: CGFloat = 0
  @State private var addingPlace = false
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @ScaledMetric(relativeTo: .largeTitle) private var lineHeight: CGFloat = 41

  init(services: AppServices, router: ReminderRouter, onSettings: (() -> Void)? = nil) {
    self.services = services
    self.router = router
    self.onSettings = onSettings
    _model = State(
      initialValue: SortearModel(
        places: services.places, draw: services.draw, location: services.location,
        settings: services.settings, visits: services.visits))
  }

  var body: some View {
    GeometryReader { proxy in
      ScrollView {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
          ContextMenus(model: model)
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
    // Two people choosing together, above the tabs like the draw (BR23.1). On the inner
    // view, so it never shares a view with the cover of the round.
    .fullScreenCover(item: duo, onDismiss: roundClosed) { duo in
      DuoFlowView(model: duo, services: services)
    }
    .safeAreaInset(edge: .bottom) { actionBar }
    .safeAreaInset(edge: .top, spacing: 0) {
      Masthead(count: model.load == .ready ? model.candidates.count : nil, onSettings: onSettings)
    }
    .background(Theme.background)
    .onChange(of: model.duo?.id) {
      if model.duo != nil {
        router.isRoundOpen = true
        services.review?.cancelPending()
      }
    }
    .task {
      await model.start()
      #if DEBUG
        TimeSignpost.end("abrir")
      #endif
    }
    // Places added, edited or removed on the other tabs count here at once.
    .onAppear {
      model.refreshPlaces()
      if model.load == .ready { model.reloadVisits() }
    }
    .sheet(isPresented: $addingPlace, onDismiss: { model.refreshPlaces() }) {
      PlaceEditorView(services: services, editing: nil, router: router) { _ in
        addingPlace = false
      }
    }
    #if DEBUG
      .onChange(of: model.canDraw, initial: true) {
        if model.canDraw { TimeMarks.drawEnabled() }
      }
    #endif
    .onChange(of: model.load) {
      if model.load == .ready {
        LaunchSignpost.end()
        services.backup?.afterReady()
      }
    }
    .onChange(of: scenePhase) { old, new in
      if old == .background || new == .active {
        Task { await model.refreshLocation() }
      }
      if new == .active, model.load == .ready {
        model.reloadVisits()
      }
    }
    .onChange(of: model.round?.id) {
      if model.round != nil {
        router.isRoundOpen = true
        services.review?.cancelPending()
      }
    }
    // A tapped reminder ends the round before going to the record (BR9.4).
    .onChange(of: router.destination, initial: true) {
      if router.destination != nil {
        model.finishRound()
        services.review?.cancelPending()
      }
    }
    .onChange(of: services.location.authorization) {
      Task { await model.refreshLocation() }
    }
    .fullScreenCover(item: round, onDismiss: roundClosed) { round in
      DrawFlowView(
        round: round, order: model.candidates.map(\.id), services: services,
        onClose: model.finishRound)
    }
  }

  private func roundClosed() {
    router.isRoundOpen = false
    model.reloadVisits()
  }

  private var duo: Binding<DuoModel?> {
    Binding(get: { model.duo }, set: { if $0 == nil { model.finishRound() } })
  }

  private var round: Binding<DrawRound?> {
    Binding(get: { model.round }, set: { if $0 == nil { model.finishRound() } })
  }

  @ViewBuilder
  private func content(in size: CGSize) -> some View {
    switch model.load {
    case .loading:
      ProgressView("Carregando os lugares…")
        .frame(maxWidth: .infinity, minHeight: lineHeight * 3)
    case .failed:
      StateCard(
        prop: .crack, title: "O prato escorregou.",
        message: model.error ?? "Não deu para carregar os lugares.",
        action: ("Tentar de novo", "sortear.retry", { Task { await model.start() } }))
    case .ready:
      if let message = model.visitsError {
        StateCard(
          prop: .crack, title: "O prato escorregou.", message: message,
          messageID: "sortear.visitsError",
          action: ("Tentar de novo", "sortear.visitsRetry", { model.reloadVisits() }))
      } else if let state = model.searchState ?? model.emptyState {
        EmptyStateView(
          state: state, retry: { Task { await model.retry() } },
          addPlace: { addingPlace = true })
      } else if model.source == .nearby {
        Text(
          model.isSearching
            ? "Buscando lugares perto de você…"
            : "Vamos buscar restaurantes no Apple Maps perto de você."
        )
        .font(Theme.board)
        .foregroundStyle(Theme.textPrimary)
        .frame(maxWidth: .infinity, minHeight: lineHeight * 3, alignment: .leading)
        .accessibilityIdentifier("sortear.nearbyHint")
      } else {
        CandidateBoard(
          candidates: model.candidates, countLabel: model.countLabel,
          lines: boardLines(in: size.height), width: size.width - 2 * Theme.Space.margin)
      }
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
      if model.searchState == nil, model.emptyState == nil,
        let message = model.load == .ready ? model.error : nil
      {
        Text(message)
          .font(Theme.meta)
          .foregroundStyle(Theme.textSecondary)
          .multilineTextAlignment(.center)
          .accessibilityIdentifier("sortear.reason")
      }
      Button(model.isSearching ? "Buscando…" : model.drawTitle) {
        if model.isDuo {
          model.startDuo()
        } else {
          Task { await model.draw() }
        }
      }
      .buttonStyle(CapsuleActionStyle())
      .disabled(!model.canDraw)
      .accessibilityIdentifier(model.isDuo ? "sortear.startDuo" : "sortear.draw")
    }
    .padding(.horizontal, Theme.Space.margin)
    .padding(.vertical, Theme.Space.m)
    .background(Theme.background)
  }
}

/// Real candidate names; not tappable.
struct CandidateBoard: View {
  let candidates: [SavedPlace]
  let countLabel: String
  let lines: Int
  let width: CGFloat
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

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
          .lineLimit(
            AccessibilityRules.lineLimit(
              normal: 2, accessibility: dynamicTypeSize.isAccessibilitySize)
          )
          .transition(.opacity)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: shown.map(\.id))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(countLabel)
    .announcing(countLabel, announcesFirst: false)
    .accessibilityIdentifier("sortear.board")
    .accessibilityAction(named: "Ouvir os lugares") {
      AccessibilityNotification.Announcement(candidates.map(\.name).joined(separator: ", "))
        .post()
    }
  }

  private func linesNeeded(_ place: SavedPlace) -> Int {
    let size = UIFont.preferredFont(forTextStyle: .largeTitle).pointSize
    let font = UIFont.systemFont(ofSize: size, weight: .heavy)
    return (place.name as NSString).size(withAttributes: [.font: font]).width > width ? 2 : 1
  }
}

/// What the craving words need from the model behind them.
@MainActor
protocol CravingMarking: AnyObject {
  var visibleCravings: [Cuisine] { get }
  var cravingStates: [Cuisine: CravingState] { get }
  var showsMore: Bool { get set }
  func state(of cuisine: Cuisine) -> CravingState
  func toggle(_ cuisine: Cuisine)
}

extension SortearModel: CravingMarking {
  var cravingStates: [Cuisine: CravingState] { marks }
}

extension DuoModel: CravingMarking {}

/// Cravings as words: a tap goes neutral, included, avoided. Marked with a sign and a
/// stroke, never by color alone (BR2.3).
struct CravingWords: View {
  let model: any CravingMarking
  /// Where the identifiers start: the choosing screen and the two-person turns share this.
  var idPrefix = "sortear"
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
          .accessibilityIdentifier("\(idPrefix).more")
      }
    }
    .sensoryFeedback(.impact(weight: .light), trigger: model.cravingStates)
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
    .accessibilityIdentifier("\(idPrefix).craving.\(cuisine.rawValue)")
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
