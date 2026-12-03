//
//  VisitLabels.swift
//  ChooseThere V2
//
//  The words for a visit's tags and answers, shared by the record form and a place's
//  timeline.
//

extension VisitTag {
  var title: String {
    switch self {
    case .bomCustoBeneficio: "Bom custo-benefício"
    case .ambienteAgradavel: "Ambiente agradável"
    case .atendimentoExcelente: "Atendimento excelente"
    case .comidaIncrivel: "Comida incrível"
    case .demorou: "Demorou"
    case .decepcionante: "Decepcionante"
    }
  }
}

extension WouldReturn {
  /// The answer to "Voltaria?".
  var title: String {
    switch self {
    case .yes: "Sim"
    case .maybe: "Talvez"
    case .no: "Não"
    }
  }
}
