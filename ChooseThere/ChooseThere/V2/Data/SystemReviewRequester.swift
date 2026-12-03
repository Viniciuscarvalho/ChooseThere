//
//  SystemReviewRequester.swift
//  ChooseThere V2
//
//  The only file that touches StoreKit: it asks the system for its review request, which
//  decides by itself whether to show it (BR25.1).
//

import StoreKit
import UIKit

@MainActor
struct SystemReviewRequester: ReviewRequesting {
  func request() async -> Bool {
    let scene = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first { $0.activationState == .foregroundActive }
    guard let scene else { return false }
    AppStore.requestReview(in: scene)
    return true
  }
}
