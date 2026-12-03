//
//  V2ImportRulesTests.swift
//  ChooseThereTests
//
//  Merge, settings from the file and the first run (BR24.2 to BR24.4, BR24.7, BR24.9, BR24.11).
//

import XCTest

@testable import ChooseThere

final class V2ImportMergerTests: XCTestCase {
  private func saved(_ id: String, name: String = "Local", wantToGo: Bool = false) -> SavedPlace {
    SavedPlace(id: id, name: name, cuisine: .bar, wantToGo: wantToGo)
  }

  private func visit(_ id: String, rating: Int = 3, photo: Data? = nil) -> PlaceVisit {
    var value = BackupFixtures.visit(id).value
    value.rating = rating
    value.photo = photo
    return value
  }

  private func file(
    places: [BackupDocument.Place] = [], visits: [BackupDocument.Visit] = [],
    pending: BackupDocument.Pending? = nil
  ) -> BackupDocument {
    BackupFixtures.document(places: places, visits: visits, pending: pending)
  }

  private func pending(_ id: String) -> PendingBora {
    PendingBora(
      id: id, restaurantId: "a", restaurantName: "Bora \(id)", cuisine: .bar,
      createdAt: BackupFixtures.base)
  }

  func testReplaceBringsEverythingFromTheFileAndWipesTheRest() {
    let document = file(
      places: [BackupFixtures.place("a")], visits: [BackupFixtures.visit("v")],
      pending: BackupDocument.Pending(pending("p")))
    let writes = ImportMerger.replace(file: document)

    XCTAssertTrue(writes.removeAll)
    XCTAssertEqual(writes.places.map(\.id), ["a"])
    XCTAssertEqual(writes.visits.map(\.id), ["v"])
    XCTAssertEqual(writes.pendingBora, .set(pending("p")))
  }

  func testReplaceWithoutAPendingRemovesTheLocalOne() {
    XCTAssertEqual(
      ImportMerger.replace(file: file(places: [BackupFixtures.place("a")])).pendingBora, .set(nil))
  }

  func testMergeReplacesTheFieldsOfASameIdPlace() {
    let local = LocalSnapshot(places: [saved("a", name: "Antes")], visits: [], pendingBora: nil)
    let writes = ImportMerger.merge(local: local, file: file(places: [BackupFixtures.place("a")]))

    XCTAssertFalse(writes.removeAll)
    XCTAssertEqual(writes.places.first?.name, "Lugar a")
  }

  func testWantToGoIsALogicalOrNeverFalseningTheLocalOne() {
    for (localValue, fileValue) in [(true, false), (false, true), (true, true), (false, false)] {
      let local = LocalSnapshot(
        places: [saved("a", wantToGo: localValue)], visits: [], pendingBora: nil)
      let writes = ImportMerger.merge(
        local: local, file: file(places: [BackupFixtures.place("a", wantToGo: fileValue)]))
      XCTAssertEqual(writes.places.first?.wantToGo, localValue || fileValue)
    }
  }

  func testANewPlaceEntersAndAnAbsentOneStays() {
    let local = LocalSnapshot(places: [saved("keep")], visits: [], pendingBora: nil)
    let writes = ImportMerger.merge(local: local, file: file(places: [BackupFixtures.place("new")]))
    XCTAssertEqual(writes.places.map(\.id), ["new"], "only what the file brings is written")
    XCTAssertFalse(writes.removeAll)
  }

  func testASameIdVisitReplacesTheFieldsAndKeepsTheLocalPhoto() {
    let photo = Data([1, 2, 3])
    let local = LocalSnapshot(places: [], visits: [visit("v", rating: 1, photo: photo)], pendingBora: nil)
    let writes = ImportMerger.merge(
      local: local, file: file(visits: [BackupFixtures.visit("v")]))
    XCTAssertEqual(writes.visits.first?.rating, 4)
    XCTAssertEqual(writes.visits.first?.photo, photo)
  }

  func testThePendingFromTheFileOnlyEntersWithoutALocalOne() {
    let incoming = BackupDocument.Pending(pending("file"))
    let without = ImportMerger.merge(
      local: LocalSnapshot(places: [], visits: [], pendingBora: nil),
      file: file(places: [BackupFixtures.place("a")], pending: incoming))
    XCTAssertEqual(without.pendingBora, .set(pending("file")))

    let with = ImportMerger.merge(
      local: LocalSnapshot(places: [], visits: [], pendingBora: pending("local")),
      file: file(places: [BackupFixtures.place("a")], pending: incoming))
    XCTAssertEqual(with.pendingBora, .keep)
  }

  func testMergingTwiceGivesTheSameWrites() {
    let document = file(
      places: [BackupFixtures.place("a", wantToGo: true)], visits: [BackupFixtures.visit("v")])
    let local = LocalSnapshot(places: [saved("a", wantToGo: true)], visits: [], pendingBora: nil)
    let first = ImportMerger.merge(local: local, file: document)
    // After the first run the local state holds what was written.
    let after = LocalSnapshot(places: first.places, visits: first.visits, pendingBora: nil)
    XCTAssertEqual(ImportMerger.merge(local: after, file: document), first)
  }

  func testMergerRunsOutsideTheMainActor() async {
    let document = file(places: [BackupFixtures.place("a")])
    let count = await Task.detached {
      ImportMerger.merge(
        local: LocalSnapshot(places: [], visits: [], pendingBora: nil), file: document
      ).places.count
    }.value
    XCTAssertEqual(count, 1)
  }
}

final class V2SettingsApplierTests: XCTestCase {
  private func settings(_ mutate: (inout BackupDocument.Settings) -> Void) -> BackupDocument.Settings {
    var value = BackupDocument.Settings(AppSettings())
    mutate(&value)
    return value
  }

  func testValidFieldsAreApplied() {
    let file = settings {
      $0.city = "Recife"
      $0.learningEnabled = false
      $0.repeatLimit = 30
      $0.lastSource = "nearby"
      $0.lastDistance = "km10"
      $0.lastCompany = "duo"
    }
    let result = SettingsApplier.apply(file, to: AppSettings())

    XCTAssertEqual(result.city, "Recife")
    XCTAssertFalse(result.learningEnabled)
    XCTAssertEqual(result.repeatLimit, 30)
    XCTAssertEqual(result.lastSource, .nearby)
    XCTAssertEqual(result.lastDistance, .km10)
    XCTAssertEqual(result.lastCompany, .duo)
  }

  func testInvalidFieldsAreIgnoredOneByOne() {
    let file = settings {
      $0.city = "   "
      $0.repeatLimit = 51
      $0.lastSource = "marte"
      $0.lastDistance = "km1"
    }
    var local = AppSettings()
    local.city = "Natal"
    local.repeatLimit = 7
    let result = SettingsApplier.apply(file, to: local)

    XCTAssertEqual(result.city, "Natal")
    XCTAssertEqual(result.repeatLimit, 7)
    XCTAssertEqual(result.lastSource, .myList)
    XCTAssertEqual(result.lastDistance, .km1, "a valid field next to invalid ones still applies")

    var negative = file
    negative.repeatLimit = -1
    XCTAssertEqual(SettingsApplier.apply(negative, to: local).repeatLimit, 7)
  }

  func testTheLimitEdgesAreValid() {
    XCTAssertEqual(SettingsApplier.apply(settings { $0.repeatLimit = 0 }, to: AppSettings()).repeatLimit, 0)
    XCTAssertEqual(SettingsApplier.apply(settings { $0.repeatLimit = 50 }, to: AppSettings()).repeatLimit, 50)
  }

  func testTheLocalMarkersAreNeverApplied() {
    let file = settings {
      $0.onboardingDone = true
      $0.v1NoticeSeen = true
    }
    var local = AppSettings()
    local.catalogLoaded = true
    let result = SettingsApplier.apply(file, to: local)

    XCTAssertFalse(result.onboardingDone)
    XCTAssertFalse(result.v1NoticeSeen)
    XCTAssertTrue(result.catalogLoaded)
  }

  func testNilChangesNothing() {
    var local = AppSettings()
    local.city = "Manaus"
    XCTAssertEqual(SettingsApplier.apply(nil, to: local), local)
  }
}

final class V2FirstRunRulesTests: XCTestCase {
  func testTheStepsGoFromCityToLocationToDone() {
    let settings = AppSettings()
    XCTAssertEqual(FirstRunRules.step(settings: settings, cityConfirmed: false), .city)
    XCTAssertEqual(FirstRunRules.step(settings: settings, cityConfirmed: true), .location)
    var done = settings
    done.onboardingDone = true
    XCTAssertEqual(FirstRunRules.step(settings: done, cityConfirmed: false), .done)
    XCTAssertEqual(FirstRunRules.step(settings: done, cityConfirmed: true), .done)
  }

  func testTheV1NoticeNeedsV1DataAndAFinishedFirstRunAndNotYetSeen() {
    var settings = AppSettings()
    settings.onboardingDone = true
    XCTAssertTrue(FirstRunRules.shouldShowV1Notice(settings: settings, hasV1Data: true))
    XCTAssertFalse(FirstRunRules.shouldShowV1Notice(settings: settings, hasV1Data: false))

    settings.v1NoticeSeen = true
    XCTAssertFalse(FirstRunRules.shouldShowV1Notice(settings: settings, hasV1Data: true))

    var fresh = AppSettings()
    fresh.onboardingDone = false
    XCTAssertFalse(FirstRunRules.shouldShowV1Notice(settings: fresh, hasV1Data: true))
  }

  func testTheCityListHasThe27CapitalsAndSaoPauloIsTheDefault() {
    XCTAssertEqual(CityList.capitals.count, 27)
    XCTAssertEqual(Set(CityList.capitals).count, 27)
    XCTAssertTrue(CityList.capitals.contains("São Paulo"))
    XCTAssertTrue(CityList.capitals.contains("Brasília"))
    XCTAssertEqual(AppSettings().city, CityList.defaultCity)
    XCTAssertEqual(CityList.defaultCity, "São Paulo")
    XCTAssertFalse(CityList.capitals.contains(""))
  }

  @MainActor func testTheListMatchesTheV1Capitals() {
    XCTAssertEqual(
      Set(CityList.capitals), Set(CityCatalog.brazilianCapitals.map(\.city)))
  }
}
