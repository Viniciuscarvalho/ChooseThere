//
//  AppTab.swift
//  ChooseThere V2
//
//  The four tabs of the bar, in order (BR22.1).
//

nonisolated enum AppTab: CaseIterable, Hashable, Sendable {
  case sortear, lugares, queroIr, visitas

  /// The app opens on Sortear.
  static let initial = AppTab.sortear

  /// A tapped reminder goes to the visits (BR9.4).
  static let reminderDestination = AppTab.visitas

  var title: String {
    switch self {
    case .sortear: "Sortear"
    case .lugares: "Lugares"
    case .queroIr: "Quero ir"
    case .visitas: "Visitas"
    }
  }

  var systemImage: String {
    switch self {
    case .sortear: "dice"
    case .lugares: "mappin.and.ellipse"
    case .queroIr: "bookmark"
    case .visitas: "list.bullet"
    }
  }
}
