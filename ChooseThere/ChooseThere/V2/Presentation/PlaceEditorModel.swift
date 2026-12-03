//
//  PlaceEditorModel.swift
//  ChooseThere V2
//
//  State of the place editor: the draft, the position search, the warning about a similar
//  place and the save (BR17.1 to BR17.6, NFR9.23).
//

import Observation
import OSLog

@MainActor
@Observable
final class PlaceEditorModel {
  enum Outcome: Equatable {
    /// `withoutPosition`: the search found nothing and the place went in without one.
    case saved(SavedPlace, withoutPosition: Bool)
  }

  var draft: PlaceDraft
  private(set) var isSaving = false
  /// What failed and what to do; the draft stays as it is (BR17.5).
  private(set) var error: String?
  /// A saved place like this one; nothing is written until the person chooses (BR17.3).
  private(set) var duplicate: SavedPlace?
  /// The person chose to open the similar place instead of saving.
  private(set) var existing: SavedPlace?
  private(set) var outcome: Outcome?

  /// The position found for this attempt, kept for "Salvar mesmo assim".
  private var attempt: (position: Coordinate?, searched: Bool)?

  @ObservationIgnored private let places: any PlacesProviding
  @ObservationIgnored private let resolver: any PlaceResolving
  @ObservationIgnored private let settings: any SettingsStoring

  init(
    places: any PlacesProviding,
    resolver: any PlaceResolving,
    settings: any SettingsStoring,
    editing: SavedPlace? = nil
  ) {
    self.places = places
    self.resolver = resolver
    self.settings = settings
    draft = editing.map(PlaceDraft.init(editing:)) ?? PlaceDraft()
  }

  var issues: [PlaceDraftIssue] { PlaceDraftRules.issues(draft) }
  var canSave: Bool { PlaceDraftRules.canSave(draft) && !isSaving }
  var isEditing: Bool { draft.isEditing }

  func save() async {
    await write(confirmedDuplicate: false)
  }

  /// "Salvar mesmo assim".
  func saveAnyway() async {
    await write(confirmedDuplicate: true)
  }

  /// "Abrir o existente": nothing is written.
  func openExisting() {
    existing = duplicate
    duplicate = nil
  }

  func dismissDuplicate() {
    duplicate = nil
  }

  private func write(confirmedDuplicate: Bool) async {
    guard canSave, outcome == nil else { return }
    isSaving = true
    defer { isSaving = false }
    error = nil
    duplicate = nil

    let city = draft.original?.city ?? settings.current.city
    var position: Coordinate?
    if PlaceDraftRules.needsPosition(draft) {
      if confirmedDuplicate, let attempt, attempt.searched {
        position = attempt.position
      } else {
        let address = draft.address.trimmingCharacters(in: .whitespacesAndNewlines)
        position = await resolver.position(
          address: address.isEmpty ? nil : address,
          name: draft.name.trimmingCharacters(in: .whitespacesAndNewlines), city: city)
        attempt = (position, true)
      }
    }

    if !confirmedDuplicate {
      let saved: [SavedPlace]
      do throws(DataStoreError) {
        saved = try places.all()
      } catch {
        // Without the list there is no safe comparison: nothing is written.
        fail("compare", error)
        return
      }
      if let similar = PlaceDraftRules.duplicate(of: draft, position: position, in: saved) {
        duplicate = similar
        return
      }
    }

    let place = PlaceDraftRules.place(from: draft, position: position, city: city)
    do throws(DataStoreError) {
      try places.save(place)
    } catch {
      fail("save", error)
      return
    }
    let missing = PlaceDraftRules.needsPosition(draft) && position == nil
    outcome = .saved(place, withoutPosition: missing)
  }

  private func fail(_ operation: String, _ kind: DataStoreError) {
    AppLog.places.error("editor \(operation, privacy: .public) \(String(describing: kind), privacy: .public)")
    error =
      "Não deu para salvar. O que você preencheu continua aqui. Toque em Salvar para tentar de novo."
  }
}
