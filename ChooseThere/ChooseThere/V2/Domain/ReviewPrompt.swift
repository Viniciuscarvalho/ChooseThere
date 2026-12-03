//
//  ReviewPrompt.swift
//  ChooseThere V2
//
//  When the system review request is made: after a visit saved with a high rating, at most
//  once per version, never in the middle of a flow (BR25.1 to BR25.3). Pure: the clock
//  comes in by parameter.
//

import Foundation

nonisolated struct ReviewPromptState: Equatable, Sendable {
  var lastPromptedVersion: String?
  var lastPromptedAt: Date?

  init(lastPromptedVersion: String? = nil, lastPromptedAt: Date? = nil) {
    self.lastPromptedVersion = lastPromptedVersion
    self.lastPromptedAt = lastPromptedAt
  }
}

nonisolated struct ReviewPromptInput: Equatable, Sendable {
  /// Whether the visit was really written.
  var saved: Bool
  /// The rating of the visit just saved.
  var rating: Int
  /// Every visit rated 4 or more, the one just saved included.
  var highRatedVisits: Int
  var onboardingDone: Bool
  var inFlow: Bool
  var currentVersion: String
  var now: Date
  var state: ReviewPromptState
}

/// Declared in the order the rules are checked.
nonisolated enum ReviewSkipReason: String, Equatable, Sendable {
  case saveFailed, lowRating, belowThreshold, firstRunPending, inFlow
  case alreadyAskedThisVersion, askedRecently
}

nonisolated enum ReviewDecision: Equatable, Sendable {
  case request
  case skip(ReviewSkipReason)

  /// The only thing that goes to the log: never a name, a rating or a date.
  var logName: String {
    switch self {
    case .request: "request"
    case .skip(let reason): "skip.\(reason.rawValue)"
    }
  }
}

nonisolated enum ReviewPromptRules {
  static let highRating = 4
  static let minimumHighVisits = 3
  static let respite: TimeInterval = 90 * 86_400

  static func decide(_ input: ReviewPromptInput) -> ReviewDecision {
    if !input.saved { return .skip(.saveFailed) }
    if input.rating < highRating { return .skip(.lowRating) }
    if input.highRatedVisits < minimumHighVisits { return .skip(.belowThreshold) }
    if !input.onboardingDone { return .skip(.firstRunPending) }
    if input.inFlow { return .skip(.inFlow) }
    if input.state.lastPromptedVersion == input.currentVersion {
      return .skip(.alreadyAskedThisVersion)
    }
    if let last = input.state.lastPromptedAt, input.now.timeIntervalSince(last) < respite {
      return .skip(.askedRecently)
    }
    return .request
  }
}
