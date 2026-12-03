//
//  ChooseThereApp.swift
//  ChooseThere
//
//  Created by Vinicius Carvalho Marques on 12/18/25.
//

import SwiftUI
import UserNotifications

/// Opens v2. The v1 screens stay in the project with no way in from here, and the v1
/// store (`default.store`) is neither read nor deleted.
@main
struct ChooseThereApp: App {
  @State private var app: AppModel
  /// Held here: the notification center keeps its delegate weakly.
  private let reminderRouter: ReminderRouter

  init() {
    LaunchSignpost.begin()
    _app = State(initialValue: AppComposition.makeAppModel())
    // Before the app finishes launching, so a tap that opened it is delivered. Nothing
    // is asked for here: permission comes with the first "Bora".
    reminderRouter = ReminderRouter()
    UNUserNotificationCenter.current().delegate = reminderRouter
  }

  var body: some Scene {
    WindowGroup {
      V2RootView(app: app, router: reminderRouter)
    }
  }
}
