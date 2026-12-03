//
//  ReviewPromptStore.swift
//  ChooseThere V2
//
//  The only two things kept for the review request: the version and the day it was last
//  asked. Local, outside the backup and the settings, and kept by "Apagar dados e
//  recomeçar" (BR25.3, NFR1.40).
//

import Foundation

nonisolated enum ReviewKeys {
  static let lastPromptedVersion = "v2.review.lastPromptedVersion"
  static let lastPromptedAt = "v2.review.lastPromptedAt"
}

@MainActor
final class ReviewPromptStore: ReviewPromptStoring {
  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  /// A value of the wrong type reads as absent.
  func load() -> ReviewPromptState {
    ReviewPromptState(
      lastPromptedVersion: defaults.object(forKey: ReviewKeys.lastPromptedVersion) as? String,
      lastPromptedAt: defaults.object(forKey: ReviewKeys.lastPromptedAt) as? Date)
  }

  func markPrompted(version: String, at date: Date) {
    defaults.set(version, forKey: ReviewKeys.lastPromptedVersion)
    defaults.set(date, forKey: ReviewKeys.lastPromptedAt)
  }
}
