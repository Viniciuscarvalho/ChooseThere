//
//  DuoModel.swift
//  ChooseThere V2
//
//  State of the two-person mode: the turns, the marks of the turn in progress, the
//  combined draw and what is said when nothing comes out. The marks live only here, in
//  memory: nothing is stored, logged or exported (BR23.2 to BR23.7, NFR1.24).
//

import Observation
import SwiftUI

@MainActor
@Observable
final class DuoModel: Identifiable {
  /// What the result stage shows.
  enum Outcome: Equatable {
    case round(DrawRound)
    /// The two sets of cravings have nothing in common (BR23.5).
    case noCommonCraving(String)
    /// The combined marks leave no place (BR23.5).
    case noPlace(String)
    /// A failure with its own screen on the choosing screen, and no suggestion by cuisine.
    case emptyState(EmptyState)
    case failed(String)

    /// The words of the outcome, if it says any.
    var text: String? {
      switch self {
      case .round: nil
      case .noCommonCraving(let text), .noPlace(let text), .failed(let text): text
      case .emptyState(let state): state.message
      }
    }
  }

  nonisolated static let drawFailed = "Não deu para sortear. Tente de novo."

  private(set) var session = DuoSession()
  private(set) var handoffTarget = DuoHandoffTarget.second
  private(set) var outcome: Outcome?
  private(set) var counter: DrawCount?
  /// The first names of the places in the running of this turn (BR23.2).
  private(set) var counterNames: [String] = []
  private(set) var isDrawing = false
  var showsMore = false

  /// The identity of the screen; it does not change when the session starts over.
  nonisolated let id: String

  @ObservationIgnored private let base: DrawFilters
  @ObservationIgnored private let drawing: any DrawServing
  @ObservationIgnored private let onExit: () -> Void
  /// Each count takes the next number; an answer for an older number is dropped.
  @ObservationIgnored private var countGeneration = 0

  init(base: DrawFilters, draw: any DrawServing, onExit: @escaping () -> Void = {}) {
    let first = DuoSession()
    session = first
    id = first.id
    self.base = base
    drawing = draw
    self.onExit = onExit
  }

  var turn: DuoTurn { session.turn }

  var round: DrawRound? {
    if case .round(let round) = outcome { round } else { nil }
  }

  // MARK: - What a turn shows

  /// Only the marks of the person in the turn: nothing at the handoff or at the result.
  var turnMarks: DuoMarks? {
    switch session.turn {
    case .first: session.firstMarks
    case .second: session.secondMarks
    case .handoff, .result: nil
    }
  }

  func state(of cuisine: Cuisine) -> CravingState {
    turnMarks?.state(of: cuisine) ?? .neutral
  }

  /// The eight most used cravings; the other two are behind "Mais" unless marked.
  var visibleCravings: [Cuisine] {
    Cuisine.allCases
      .sorted { $0.sortOrder < $1.sortOrder }
      .filter { showsMore || $0.sortOrder < 8 || state(of: $0) != .neutral }
  }

  /// With "Perto de mim" there is no count (BR23.2).
  var showsCounter: Bool { base.source == .myList }

  /// The states of the turn, to react to a change.
  var cravingStates: [Cuisine: CravingState] { turnMarks?.states ?? [:] }

  func toggle(_ cuisine: Cuisine) {
    switch session.turn {
    case .first: session.firstMarks.toggle(cuisine)
    case .second: session.secondMarks.toggle(cuisine)
    case .handoff, .result: return
    }
    // The answer being waited for was asked with marks that are gone.
    countGeneration += 1
  }

  /// "3 lugares na disputa", for the turn in progress; nothing without a counter.
  var counterLabel: String? {
    guard showsCounter, let count = counter?.value else { return nil }
    return "\(CountText.places(count)) na disputa"
  }

  /// Forgets the number and the names, and drops any answer still on its way: the inputs
  /// of the counter changed (a turn ended, the session started over).
  private func clearCounter() {
    countGeneration += 1
    counter = nil
    counterNames = []
  }

  /// The count of the turn: the source, the distance and the marks of this turn only
  /// (NFR2.18).
  func refreshCounter() async {
    countGeneration += 1
    let number = countGeneration
    guard showsCounter, let marks = turnMarks else {
      counter = nil
      counterNames = []
      return
    }
    let filters = DrawFilters(marks: marks.states, distance: base.distance, source: base.source)
    let preview = try? await drawing.preview(filters)
    guard number == countGeneration else { return }
    counter = preview?.count
    counterNames = Array((preview?.names ?? []).prefix(BoardLayout.maximumNames))
  }

  // MARK: - Moving on

  func finishFirstTurn() {
    guard session.turn == .first else { return }
    session.turn = .handoff
    handoffTarget = .second
    clearCounter()
  }

  func passPhone() {
    guard session.turn == .handoff else { return }
    session.turn = handoffTarget == .second ? .second : .first
    clearCounter()
  }

  /// Combines the marks and draws with the normal draw (BR23.4, BR23.6).
  func drawTogether() async {
    guard session.turn == .second else { return }
    await combineAndDraw()
  }

  private func combineAndDraw() async {
    guard !isDrawing else { return }
    isDrawing = true
    defer { isDrawing = false }
    switch DuoCombining.filters(
      first: session.firstMarks, second: session.secondMarks, base: base)
    {
    case .noCommonCraving(let loosen):
      finish(.noCommonCraving(DuoMessages.noCommonCraving(loosen)))
    case .ready(let filters):
      do throws(DrawError) {
        finish(.round(try await drawing.startRound(filters)))
      } catch {
        switch error {
        case .superseded: break
        case .noMatch: finish(.noPlace(DuoMessages.noPlace(DuoLoosen(distance: base.distance))))
        case .emptyList: finish(.emptyState(EmptyState(kind: .emptyList)))
        case .onlyWouldNotReturn: finish(.emptyState(EmptyState(kind: .onlyWouldNotReturn)))
        case .noLocation: finish(.emptyState(EmptyState(kind: .noLocation)))
        case .offline: finish(.emptyState(EmptyState(kind: .offline)))
        case .searchFailed: finish(.emptyState(EmptyState(kind: .searchFailed)))
        case .data: finish(.failed(Self.drawFailed))
        }
      }
    }
  }

  /// "Tentar de novo" after a failure of the draw: the same marks, still not shown. The
  /// screen stays on the failure while it waits, so the marks of the second person are never
  /// on it; an answer that is dropped leaves the failure as it was. After anything else
  /// there is nothing to retry.
  func retryDraw() async {
    guard session.turn == .result, canRetry else { return }
    await combineAndDraw()
  }

  /// A failure of the search or of the data can be retried; an empty combination cannot.
  var canRetry: Bool {
    switch outcome {
    case .failed: true
    case .emptyState(let state): state.kind == .offline || state.kind == .searchFailed
    default: false
    }
  }

  private func finish(_ outcome: Outcome) {
    self.outcome = outcome
    session.turn = .result
    clearCounter()
  }

  /// "Recomeçar": the handoff first, then a neutral turn of the first person (BR23.5).
  /// A result is closed, not restarted.
  func restart() {
    guard session.turn == .result, round == nil else { return }
    session = DuoSession(id: session.id)
    session.turn = .handoff
    handoffTarget = .first
    outcome = nil
    showsMore = false
    clearCounter()
  }

  // MARK: - Leaving (BR23.3)

  /// "Cancelar" at any turn.
  func cancel() {
    leave()
  }

  /// Closing the result.
  func close() {
    leave()
  }

  private func leave() {
    session = DuoSession(id: session.id)
    outcome = nil
    clearCounter()
    onExit()
  }

  // MARK: - The system closing the cover

  /// Only the result may be closed by the system; the turns and the handoff leave only by
  /// "Cancelar" (BR23.2). A full-screen cover has no swipe to close: what can reach it is
  /// the VoiceOver escape gesture, handled by `escape()`.
  var allowsSystemDismiss: Bool { session.turn == .result }

  /// The VoiceOver escape gesture. In a turn or at the handoff it leaves nothing changed and
  /// answers with the way out; at the result it closes, as the close button does.
  func escape() -> String? {
    guard allowsSystemDismiss else { return "Para sair, use Cancelar." }
    close()
    return nil
  }

  // MARK: - Background (BR23.7)

  /// The cover hides the marks of the turns and the handoff; the result has none.
  func isCovered(scenePhase: ScenePhase) -> Bool {
    session.turn != .result && DuoPrivacy.isCovered(scenePhase: scenePhase)
  }
}
