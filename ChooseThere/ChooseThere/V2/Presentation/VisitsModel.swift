//
//  VisitsModel.swift
//  ChooseThere V2
//
//  State of the visits screen: the pending "Bora" and the recorded visits.
//

import Observation

@MainActor
@Observable
final class VisitsModel {
  private(set) var pending: PendingBora?
  private(set) var items: [PlaceVisit] = []
  private(set) var error: String?

  @ObservationIgnored private let visits: any VisitRecording

  init(visits: any VisitRecording) {
    self.visits = visits
  }

  func load() {
    do throws(DataStoreError) {
      pending = try visits.pendingBora()
      items = try visits.visits()
      error = nil
    } catch {
      self.error = "Não deu para ler suas visitas."
    }
  }

  /// "Não fui": discards the pending "Bora" without a visit (BR4.3).
  func notWent() {
    do throws(DataStoreError) {
      try visits.discardPendingBora()
      pending = nil
      error = nil
    } catch {
      self.error = "Não deu para descartar. Tente de novo."
    }
  }
}
