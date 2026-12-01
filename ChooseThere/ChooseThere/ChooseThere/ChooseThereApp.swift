//
//  ChooseThereApp.swift
//  ChooseThere
//
//  Created by Vinicius Carvalho Marques on 12/18/25.
//

import SwiftUI

/// Opens v2. The v1 screens stay in the project with no way in from here, and the v1
/// store (`default.store`) is neither read nor deleted.
@main
struct ChooseThereApp: App {
  @State private var app: AppModel

  init() {
    LaunchSignpost.begin()
    _app = State(initialValue: AppComposition.makeAppModel())
  }

  var body: some Scene {
    WindowGroup {
      V2RootView(app: app)
    }
  }
}
