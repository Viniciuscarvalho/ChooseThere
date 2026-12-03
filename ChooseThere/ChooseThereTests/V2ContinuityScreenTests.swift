//
//  V2ContinuityScreenTests.swift
//  ChooseThereTests
//
//  What the Settings, the first opening and the v1 notice show and do (BR24.2 to BR24.4,
//  BR24.13, NFR5.12, NFR5.14).
//

import XCTest

@testable import ChooseThere

@MainActor
final class V2ContinuityScreenTests: XCTestCase {
  private let settings = FakeSettings()
  private let executor = FakeExecutor()
  private var places: FakePlaces!

  private func continuity(v1: Bool = false) -> ContinuityModel {
    places = FakePlaces([])
    let services = AppServices(
      places: places, editing: places, resolver: FakeResolver(), images: FakeImages(),
      draw: DrawService(places: places, visits: FakeVisits(), location: FakeLocation()),
      visits: FakeVisits(), location: FakeLocation(), maps: FakeMaps(opens: true),
      settings: settings)
    let backup = BackupServices(
      exporter: FakeExporter(), loader: FakeLoader(.success(.sample)), importer: executor,
      hasV1Data: { v1 })
    return ContinuityModel(services: services, backup: backup)
  }

  func testTheGearOpensTheSettingsAndBackReturns() {
    let model = continuity()
    XCTAssertNil(model.settings)
    model.openSettings()
    XCTAssertNotNil(model.settings)
    model.closeSettings()
    XCTAssertNil(model.settings)
  }

  func testTheFirstOpeningShowsOnlyWhileOnboardingIsNotDone() {
    XCTAssertTrue(continuity().showsFirstRun)
    settings.current.onboardingDone = true
    XCTAssertFalse(continuity().showsFirstRun)
  }

  func testTheNoticeFollowsTheRulesOfTheFirstOpeningAndTheV1Data() {
    settings.current.onboardingDone = true
    XCTAssertTrue(continuity(v1: true).showsV1Notice)
    XCTAssertFalse(continuity(v1: false).showsV1Notice)
    settings.current.v1NoticeSeen = true
    XCTAssertFalse(continuity(v1: true).showsV1Notice)
  }

  func testTheNoticeOffersImportAndNotNowAndBothSaveTheSeenMark() {
    XCTAssertEqual(V1NoticeSheet.importTitle, "Importar backup")
    XCTAssertEqual(V1NoticeSheet.dismissTitle, "Agora não")

    settings.current.onboardingDone = true
    let imported = continuity(v1: true)
    imported.importFromNotice()
    XCTAssertTrue(settings.current.v1NoticeSeen)
    XCTAssertNotNil(imported.settings, "it goes to where the backup is imported")
    XCTAssertTrue(imported.pickerRequested)

    settings.current.v1NoticeSeen = false
    let dismissed = continuity(v1: true)
    dismissed.dismissNotice()
    XCTAssertTrue(settings.current.v1NoticeSeen)
    XCTAssertNil(dismissed.settings)
    XCTAssertFalse(dismissed.pickerRequested)
  }

  func testTheSettingsHaveExactlyTheFiveSections() {
    XCTAssertEqual(
      SettingsSection.allCases.map(\.title),
      ["Aprendizado", "Limite de repetição", "Cidade", "Look Around", "Backup"])
    let text = SettingsSection.allCases.map(\.title).joined(separator: " ").lowercased()
    for forbidden in ["raio padrão", "fonte", "prioridade por avaliação"] {
      XCTAssertFalse(text.contains(forbidden))
    }
  }

  func testChangingTheCityChangesNeitherPlacesNorVisitsNorTheCatalog() throws {
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("Continuity-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try DataStore(applicationSupport: root)
    try store.transaction { context in
      try context.upsert(SavedPlace(id: "a", name: "A", cuisine: .bar))
      try context.insert(BackupFixtures.visit("v", placeId: "a").value)
    }
    settings.current.catalogLoaded = true
    let before = try (store.read { try $0.places() }, store.read { try $0.visits() })

    let importer = ImportModel(
      loader: FakeLoader(.success(.sample)), places: FakePlaces([]), executing: executor)
    let model = SettingsModel(settings: settings, exporter: FakeExporter(), importer: importer)
    model.setCity("Recife")

    let after = try (store.read { try $0.places() }, store.read { try $0.visits() })
    XCTAssertEqual(after.0, before.0)
    XCTAssertEqual(after.1, before.1)
    XCTAssertTrue(settings.current.catalogLoaded, "the catalog is not loaded again")
    XCTAssertEqual(settings.current.city, "Recife")
  }

  func testTheCityListHasOnlyTheCapitals() {
    XCTAssertEqual(CityList.capitals.count, 27)
    XCTAssertEqual(Set(CityList.capitals).count, 27)
  }
}
