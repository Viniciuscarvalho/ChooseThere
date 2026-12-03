//
//  Announcing.swift
//  ChooseThere V2
//
//  Tells VoiceOver about text that changes by itself: a count that moves, an error that
//  appears (F-07, F-08). The decision is `AnnouncementGate`.
//

import SwiftUI

private struct Announcing: ViewModifier {
  let text: String?
  let announcesFirst: Bool
  @State private var gate = AnnouncementGate()
  @State private var started = false

  func body(content: Content) -> some View {
    content
      .onChange(of: text, initial: true) {
        let isFirst = !started
        started = true
        guard gate.shouldAnnounce(text), let text else { return }
        // A count's first value is read with the screen; an error is announced as it appears.
        if isFirst && !announcesFirst { return }
        AccessibilityNotification.Announcement(text).post()
      }
  }
}

extension View {
  func announcing(_ text: String?, announcesFirst: Bool = true) -> some View {
    modifier(Announcing(text: text, announcesFirst: announcesFirst))
  }
}
