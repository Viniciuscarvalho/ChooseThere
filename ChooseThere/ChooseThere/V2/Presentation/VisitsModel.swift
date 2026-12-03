//
//  VisitsModel.swift
//  ChooseThere V2
//
//  State of the visits screen: the pending "Bora", the recorded visits and their filter.
//

import Observation
import OSLog

@MainActor
@Observable
final class VisitsModel {
  private(set) var pending: PendingBora?
  private(set) var items: [PlaceVisit] = []
  private(set) var error: String?
  /// Not persisted: each opening of the app starts at "Todos" (BR10.1).
  var filter = VisitFilter.todos

  @ObservationIgnored private let visits: any VisitRecording
  /// A failed read says nothing about there being no visit.
  private var readFailed = false

  init(visits: any VisitRecording) {
    self.visits = visits
  }

  var filteredItems: [PlaceVisit] { filter.apply(to: items) }

  /// What stands in place of the list, when there is nothing to show (BR10.1, BR10.2).
  var emptyMessage: String? {
    guard !readFailed, filteredItems.isEmpty else { return nil }
    return items.isEmpty
      ? "Registre a primeira depois de um Bora." : "Nenhuma visita neste filtro."
  }

  var offersShowAll: Bool { !readFailed && !items.isEmpty && filteredItems.isEmpty }

  func showAll() {
    filter = .todos
  }

  func load() {
    do throws(DataStoreError) {
      pending = try visits.pendingBora()
      items = try visits.visits()
      error = nil
      readFailed = false
    } catch {
      self.error = "Não deu para ler suas visitas."
      readFailed = true
    }
  }

  /// The visit with its photo, to edit. Without it the form does not open, so a save
  /// cannot erase the photo (BR7.2).
  func open(_ id: String) -> PlaceVisit? {
    do throws(DataStoreError) {
      if let visit = try visits.visit(id: id) {
        error = nil
        return visit
      }
      AppLog.visits.error("edit load failed: unknown visit")
    } catch {
      AppLog.visits.error("edit load failed: \(String(describing: error), privacy: .public)")
    }
    error = "Não deu para abrir essa visita."
    return nil
  }

  /// The tap on the reminder: the record to open, or `nil` to stay on the list (BR9.4).
  func follow(_ destination: ReminderDestination) -> PendingBora? {
    load()
    guard !readFailed else { return nil }
    return ReminderRules.pendingToOpen(tapped: destination.pendingId, current: pending)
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
