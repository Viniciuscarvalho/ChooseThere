//
//  WantToGoModel.swift
//  ChooseThere V2
//
//  State of the Quero ir tab: the marked places and "Sortear daqui" (BR19.4 to BR19.6).
//

import Observation
import OSLog

@MainActor
@Observable
final class WantToGoModel {
  private(set) var items: [SavedPlace] = []
  private(set) var error: String?
  private(set) var round: DrawRound?
  /// Why "Sortear daqui" gave nothing.
  private(set) var emptyState: EmptyState?
  private var readFailed = false
  private var isDrawing = false

  @ObservationIgnored private let places: any PlacesProviding
  @ObservationIgnored private let editing: any PlacesEditing
  @ObservationIgnored private let draw: any DrawServing

  init(
    places: any PlacesProviding, editing: any PlacesEditing, draw: any DrawServing
  ) {
    self.places = places
    self.editing = editing
    self.draw = draw
  }

  func load() {
    do throws(DataStoreError) {
      items = PlacesRules.wantToGo(try places.all())
      readFailed = false
      error = nil
    } catch {
      readFailed = true
      self.error = "Não deu para carregar os lugares."
      AppLog.places.error("want-to-go read \(String(describing: error), privacy: .public)")
    }
  }

  var countLabel: String { CountText.places(items.count) }

  /// What stands in place of the list; never for a failed read.
  var emptyMessage: String? {
    guard !readFailed, items.isEmpty else { return nil }
    return "Marque Quero ir num resultado ou num lugar."
  }

  var canDraw: Bool { !items.isEmpty && round == nil && !isDrawing }

  /// A draw only among the marked places, with no distance and no cravings (BR19.6).
  func drawFromHere() async {
    guard canDraw else { return }
    isDrawing = true
    defer { isDrawing = false }
    error = nil
    emptyState = nil
    do throws(DrawError) {
      round = try await draw.startRound(PlacesRules.wantToGoFilters)
    } catch {
      switch error {
      case .superseded: break
      case .onlyWouldNotReturn: emptyState = EmptyState(kind: .onlyWouldNotReturn)
      case .noMatch, .emptyList: emptyState = EmptyState(kind: .zeroResults)
      case .noLocation, .offline, .searchFailed, .data:
        AppLog.draw.error("want-to-go draw \(String(describing: error), privacy: .public)")
        self.error = "Não deu para sortear. Tente de novo."
      }
    }
  }

  func finishRound() {
    round = nil
  }

  /// Takes the place out of Quero ir; it stays on the list (BR19.1).
  func removeMark(_ place: SavedPlace) {
    do throws(DataStoreError) {
      try editing.setWantToGo(id: place.id, false)
      items.removeAll { $0.id == place.id }
      error = nil
    } catch {
      self.error = "Não deu para desmarcar. Tente de novo."
    }
  }
}
