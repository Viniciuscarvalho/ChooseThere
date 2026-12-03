//
//  PlaceDraft.swift
//  ChooseThere V2
//
//  What the editor holds while a place is typed, and the rules to validate it and turn it
//  into a place (BR17.1 to BR17.6). Pure: no I/O.
//

import Foundation

/// The text of the editor, in memory only. `original` is the place being edited, if any.
nonisolated struct PlaceDraft: Equatable, Sendable {
  var original: SavedPlace?
  var name = ""
  /// `nil` while the person did not choose: it follows the name (BR17.1, BR1.2).
  var cuisine: Cuisine?
  var address = ""
  var phone = ""
  var links: [String] = []
  var instagram = ""

  init() {}

  init(editing place: SavedPlace) {
    original = place
    name = place.name
    cuisine = place.cuisine
    address = place.address ?? ""
    phone = place.phone ?? ""
    links = place.links
    instagram = place.instagram ?? ""
  }

  var isEditing: Bool { original != nil }

  /// The cuisine the place will have: the chosen one, or the one the name suggests.
  var resolvedCuisine: Cuisine { cuisine ?? PlaceDraftRules.initialCuisine(name: name) }
}

nonisolated enum PlaceDraftIssue: Equatable, Sendable {
  case nameMissing, instagramInvalid, linkInvalid
}

nonisolated enum InstagramField: Equatable, Sendable {
  case empty
  case valid(String)
  case invalid
}

/// The Instagram field: a handle or a profile link, kept as the handle only (BR17.4).
nonisolated enum InstagramRules {
  static func parse(_ text: String) -> InstagramField {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty { return .empty }
    guard let url = LinkRules.instagramURL(text) else { return .invalid }
    return .valid(url.lastPathComponent)
  }

  /// Only the profile; never another page of the site.
  static func profileURL(_ handle: String) -> URL? {
    guard case .valid(let clean) = parse(handle) else { return nil }
    return LinkRules.instagramURL(clean)
  }
}

nonisolated enum PlaceDraftRules {
  /// BR1.2 over the name; `Outros` when nothing matches.
  static func initialCuisine(name: String) -> Cuisine {
    CuisineMapper.resolve(category: nil, tags: [], name: name)
  }

  static func issues(_ draft: PlaceDraft) -> [PlaceDraftIssue] {
    var issues: [PlaceDraftIssue] = []
    if trimmed(draft.name).isEmpty { issues.append(.nameMissing) }
    if InstagramRules.parse(draft.instagram) == .invalid { issues.append(.instagramInvalid) }
    let texts = draft.links.map(trimmed).filter { !$0.isEmpty }
    if texts.contains(where: { LinkRules.webURL($0) == nil }) { issues.append(.linkInvalid) }
    return issues
  }

  /// "Salvar" is active only with a valid draft (BR17.1).
  static func canSave(_ draft: PlaceDraft) -> Bool { issues(draft).isEmpty }

  /// A new place, or one whose address changed, asks for a position (BR17.2).
  static func needsPosition(_ draft: PlaceDraft) -> Bool {
    guard let original = draft.original else { return true }
    return trimmed(draft.address) != trimmed(original.address ?? "")
  }

  /// A saved place close to and named like the draft; needs a position and never counts
  /// the place being edited (BR17.3).
  static func duplicate(
    of draft: PlaceDraft, position: Coordinate?, in places: [SavedPlace]
  ) -> SavedPlace? {
    guard let position else { return nil }
    let probe = PlaceSnapshot(
      restaurantId: nil, name: trimmed(draft.name), latitude: position.latitude,
      longitude: position.longitude, address: nil, cuisine: draft.resolvedCuisine)
    return places.first {
      $0.id != draft.original?.id && !$0.archived && PlaceMatching.isSamePlace($0.snapshot, probe)
    }
  }

  /// The place to write. Editing keeps the identity and what the editor does not show
  /// (BR17.6). `position` is the one found for a new or changed address; with the address
  /// unchanged the old position stays.
  static func place(from draft: PlaceDraft, position: Coordinate?, city: String) -> SavedPlace {
    let address = trimmed(draft.address)
    var place =
      draft.original
      ?? SavedPlace(
        id: "manual-\(UUID().uuidString)", name: "", cuisine: .outros, city: city, origin: .manual)
    place.name = trimmed(draft.name)
    place.cuisine = draft.resolvedCuisine
    place.address = address.isEmpty ? nil : address
    let phone = trimmed(draft.phone)
    place.phone = phone.isEmpty ? nil : phone
    place.links = draft.links.map(trimmed).filter { !$0.isEmpty }
    if case .valid(let handle) = InstagramRules.parse(draft.instagram) {
      place.instagram = handle
    } else {
      place.instagram = nil
    }
    if needsPosition(draft) {
      place.latitude = position?.latitude
      place.longitude = position?.longitude
    }
    return place
  }

  private static func trimmed(_ text: String) -> String {
    text.trimmingCharacters(in: .whitespacesAndNewlines)
  }
}
