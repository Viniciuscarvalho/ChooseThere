//
//  ReviewPromptCoordinator.swift
//  ChooseThere V2
//
//  After a visit is saved, waits a second, decides again with what is true by then, and
//  asks the system for its review request (BR25.4). One decision at a time; any failure
//  is swallowed, because the visit is already saved and nothing here may reach the person.
//

import Foundation
import OSLog

@MainActor
final class ReviewPromptCoordinator {
  typealias Sleep = @MainActor (Duration) async throws -> Void

  /// The pause after saving: long enough for the sheet to close and the person to see the
  /// saved visit (BR25.4).
  static let defaultDelay = Duration.seconds(1)

  /// Whether a round or a reminder destination is on screen. Wired to the router when the
  /// root view is made; `false` until then.
  var inFlow: () -> Bool

  private let visits: any VisitRecording
  private let store: any ReviewPromptStoring
  private let requester: any ReviewRequesting
  private let currentVersion: String
  private let now: () -> Date
  private let sleep: Sleep
  private let delay: Duration
  private let onboardingDone: () -> Bool
  private var pending: Task<Void, Never>?
  private var generation = 0

  init(
    visits: any VisitRecording,
    store: any ReviewPromptStoring,
    requester: any ReviewRequesting,
    currentVersion: String,
    onboardingDone: @escaping () -> Bool,
    now: @escaping () -> Date = { Date() },
    sleep: @escaping Sleep = { try await Task.sleep(for: $0) },
    delay: Duration = ReviewPromptCoordinator.defaultDelay,
    inFlow: @escaping () -> Bool = { false }
  ) {
    self.visits = visits
    self.store = store
    self.requester = requester
    self.currentVersion = currentVersion
    self.onboardingDone = onboardingDone
    self.now = now
    self.sleep = sleep
    self.delay = delay
    self.inFlow = inFlow
  }

  /// A round or a reminder destination is open. An open form is not a flow: the form of
  /// the visit that was just saved is the one closing.
  static func isInFlow(_ router: ReminderRouter) -> Bool {
    router.isRoundOpen || router.destination != nil
  }

  /// Called once the visit is written. Replaces any decision still waiting.
  /// - Returns: the waiting decision, so tests can wait for it.
  @discardableResult
  func visitSaved(_ visit: PlaceVisit) -> Task<Void, Never> {
    pending?.cancel()
    generation += 1
    let mine = generation
    let rating = visit.rating
    let task = Task { [weak self] in
      guard let self else { return }
      await self.decideAndAsk(rating: rating, generation: mine)
    }
    pending = task
    return task
  }

  /// A flow opened: nothing waiting may ask anymore. A later save decides again.
  func cancelPending() {
    pending?.cancel()
    pending = nil
    generation += 1
  }

  private func decideAndAsk(rating: Int, generation mine: Int) async {
    do {
      try await sleep(delay)
    } catch {
      return
    }
    guard mine == generation, !Task.isCancelled else { return }

    // A count that cannot be read counts as none: the request simply waits.
    let high = (try? visits.ratedHighCount(atLeast: ReviewPromptRules.highRating)) ?? 0
    let decision = ReviewPromptRules.decide(
      ReviewPromptInput(
        saved: true, rating: rating, highRatedVisits: high, onboardingDone: onboardingDone(),
        inFlow: inFlow(), currentVersion: currentVersion, now: now(), state: store.load()))
    AppLog.review.info("decision \(decision.logName, privacy: .public)")
    guard decision == .request else { return }

    // Version and day are written only once the system was really asked.
    guard await requester.request() else { return }
    store.markPrompted(version: currentVersion, at: now())
  }
}
