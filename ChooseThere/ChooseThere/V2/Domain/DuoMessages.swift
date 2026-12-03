//
//  DuoMessages.swift
//  ChooseThere V2
//
//  The fixed texts of the two-person mode and when its screens are covered. They read
//  only `DuoLoosen` and the scene phase: never a cuisine, a count or a person
//  (BR23.5, BR23.7).
//

import SwiftUI

extension DuoLoosen {
  /// The distance is worth mentioning only when there is a limit to raise.
  nonisolated init(distance: DistanceLimit) {
    self = distance.meters == nil ? .cravings : .cravingsAndDistance
  }
}

nonisolated enum DuoMessages {
  /// The combination found no craving both accept.
  static func noCommonCraving(_ loosen: DuoLoosen) -> String {
    "Vocês não marcaram nenhuma vontade em comum. " + advice(loosen)
  }

  /// The draw with the combined marks found no place.
  static func noPlace(_ loosen: DuoLoosen) -> String {
    "Nenhum lugar bate com as escolhas de vocês. " + advice(loosen)
  }

  private static func advice(_ loosen: DuoLoosen) -> String {
    switch loosen {
    case .cravings: "Tentem afrouxar as vontades e os vetos."
    case .cravingsAndDistance: "Tentem afrouxar as vontades e os vetos ou aumentar a distância."
    }
  }
}

nonisolated enum DuoPrivacy {
  /// `.inactive` also happens with the Control Center and alerts: the cover is accepted
  /// there too (BR23.7).
  static func isCovered(scenePhase: ScenePhase) -> Bool {
    scenePhase != .active
  }
}
