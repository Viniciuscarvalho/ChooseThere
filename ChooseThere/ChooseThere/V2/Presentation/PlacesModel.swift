//
//  PlacesModel.swift
//  ChooseThere V2
//
//  State of the Lugares tab: the list, the search and the one-cuisine filter (BR16.1 to
//  BR16.3). The search and the filter live only in memory.
//

import Observation
import OSLog

@MainActor
@Observable
final class PlacesModel {
  enum Load: Equatable {
    case loading, ready, failed
  }

  enum Empty: Equatable {
    /// Nothing saved yet.
    case noPlaces
    /// Something saved, but the search or the filter leaves nothing.
    case noMatch
  }

  private(set) var state = Load.loading
  private(set) var error: String?
  /// What the list shows now: worked out when the places or the query change, not on
  /// every redraw (NFR2.14).
  private(set) var items: [SavedPlace] = []

  var query = PlaceListQuery() {
    didSet { refresh() }
  }

  private var all: [SavedPlace] = []
  @ObservationIgnored private let places: any PlacesProviding

  init(places: any PlacesProviding) {
    self.places = places
  }

  func load() {
    do throws(DataStoreError) {
      all = try places.all().filter { !$0.archived }
      state = .ready
      error = nil
      refresh()
    } catch {
      state = .failed
      self.error = "Não deu para carregar os lugares."
      AppLog.places.error("list read \(String(describing: error), privacy: .public)")
    }
  }

  func place(id: String) -> SavedPlace? {
    all.first { $0.id == id }
  }

  func clearQuery() {
    query = PlaceListQuery()
  }

  /// Why the list is empty, or `nil`. A failed read is not "no places".
  var emptyKind: Empty? {
    guard state == .ready, items.isEmpty else { return nil }
    return all.isEmpty ? .noPlaces : .noMatch
  }

  /// "Sem localização": the place stays on the list and in the draw (BR16.2).
  func lacksPosition(_ place: SavedPlace) -> Bool { place.coordinate == nil }

  private func refresh() {
    items = PlacesRules.list(all, query: query)
  }
}
