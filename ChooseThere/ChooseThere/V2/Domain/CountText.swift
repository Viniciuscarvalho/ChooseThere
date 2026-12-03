//
//  CountText.swift
//  ChooseThere V2
//
//  Counts in words: the singular only for exactly one, never "1 lugares" (BR25.12).
//

import Foundation

nonisolated enum CountText {
  /// "1 lugar", "0 lugares", "2 lugares". Zero takes the plural.
  static func plural(_ count: Int, one: String, other: String) -> String {
    "\(count) \(count == 1 ? one : other)"
  }

  static func places(_ count: Int) -> String { plural(count, one: "lugar", other: "lugares") }
  static func visits(_ count: Int) -> String { plural(count, one: "visita", other: "visitas") }
  static func minutes(_ count: Int) -> String { plural(count, one: "minuto", other: "minutos") }
  static func days(_ count: Int) -> String { plural(count, one: "dia", other: "dias") }
}

/// The repeat limit counts the last places visited, not days (`VisitAssessment`).
nonisolated enum RepeatLimitText {
  static func sentence(_ limit: Int) -> String {
    switch limit {
    case ...0: "Sem pausa: pode repetir qualquer lugar"
    case 1: "Não repetir o último lugar"
    default: "Não repetir os últimos \(limit) lugares"
    }
  }
}
