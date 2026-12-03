//
//  ImportMerger.swift
//  ChooseThere V2
//
//  What a "Substituir" or a "Mesclar" writes (BR24.7, BR24.11), and which of the file's
//  settings are applied. Pure: the writer applies the result in one transaction.
//

import Foundation

nonisolated enum ImportMerger {
  /// Everything from the file, after wiping what was there. The pending "Bora" of the file
  /// becomes the only one, and without one the local one goes.
  static func replace(file: BackupDocument) -> ImportWrites {
    ImportWrites(
      removeAll: true, places: file.restaurants.map(\.saved), visits: file.visits.map(\.value),
      pendingBora: .set(file.pendingBora?.value))
  }

  /// What the file brings, over what exists. The same id takes the file's fields, except
  /// that "Quero ir" is never taken away and a visit keeps its local photo. What the file
  /// does not mention stays.
  static func merge(local: LocalSnapshot, file: BackupDocument) -> ImportWrites {
    let localPlaces = Dictionary(
      local.places.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let places = file.restaurants.map { entry -> SavedPlace in
      var place = entry.saved
      if let existing = localPlaces[place.id] { place.wantToGo = existing.wantToGo || place.wantToGo }
      return place
    }

    let localVisits = Dictionary(
      local.visits.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let visits = file.visits.map { entry -> PlaceVisit in
      var visit = entry.value
      visit.photo = localVisits[visit.id]?.photo
      return visit
    }

    let pending: ImportWrites.PendingChange =
      if local.pendingBora == nil, let incoming = file.pendingBora { .set(incoming.value) } else { .keep }
    return ImportWrites(removeAll: false, places: places, visits: visits, pendingBora: pending)
  }
}

nonisolated enum SettingsApplier {
  /// Each field is checked on its own and an invalid one is ignored. The first-run and
  /// notice markers are never applied: they belong to this device (BR24.7).
  static func apply(_ file: BackupDocument.Settings?, to current: AppSettings) -> AppSettings {
    guard let file else { return current }
    var result = current
    if let city = file.city?.trimmingCharacters(in: .whitespacesAndNewlines), !city.isEmpty {
      result.city = city
    }
    if let value = file.lastSource.flatMap(PlaceSource.init(rawValue:)) { result.lastSource = value }
    if let value = file.lastDistance.flatMap(DistanceLimit.init(rawValue:)) {
      result.lastDistance = value
    }
    if let value = file.lastCompany.flatMap(CompanyMode.init(rawValue:)) { result.lastCompany = value }
    if let value = file.learningEnabled { result.learningEnabled = value }
    if let value = file.repeatLimit, (0...50).contains(value) { result.repeatLimit = value }
    return result
  }
}
