//
//  V2SettingsAndPlacesTests.swift
//  ChooseThereTests
//
//  Preferences, catalog load and recovery (BR1.1 to BR1.3, BR2.1).
//

import XCTest
import os

@testable import ChooseThere

@MainActor
final class V2SettingsAndPlacesTests: XCTestCase {
  private var root: URL!
  private var suiteName: String!
  private var defaults: UserDefaults!

  override func setUp() async throws {
    try await super.setUp()
    suiteName = "V2SettingsAndPlacesTests-\(UUID().uuidString)"
    defaults = UserDefaults(suiteName: suiteName)
    root = FileManager.default.temporaryDirectory.appendingPathComponent(suiteName, isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  }

  override func tearDown() async throws {
    defaults.removePersistentDomain(forName: suiteName)
    try? FileManager.default.removeItem(at: root)
    try await super.tearDown()
  }

  // MARK: - Settings

  func testFirstUseHasTheDefaultContext() {
    let settings = SettingsStore(defaults: defaults).current

    XCTAssertEqual(settings.city, "São Paulo")
    XCTAssertEqual(settings.lastSource, .myList)
    XCTAssertEqual(settings.lastDistance, .km3)
    XCTAssertEqual(settings.lastCompany, .normal)
    XCTAssertTrue(settings.learningEnabled)
    XCTAssertEqual(settings.repeatLimit, 10)
    XCTAssertFalse(settings.onboardingDone)
    XCTAssertFalse(settings.v1NoticeSeen)
    XCTAssertFalse(settings.catalogLoaded)
  }

  func testUpdatesPersistAndUnknownValuesFallBackToTheDefault() {
    SettingsStore(defaults: defaults).update {
      $0.lastDistance = .km10
      $0.catalogLoaded = true
    }
    XCTAssertEqual(SettingsStore(defaults: defaults).current.lastDistance, .km10)
    XCTAssertTrue(SettingsStore(defaults: defaults).current.catalogLoaded)

    defaults.set("km99", forKey: "v2.lastDistance")
    defaults.set(500, forKey: "v2.repeatLimit")
    XCTAssertEqual(SettingsStore(defaults: defaults).current.lastDistance, .km3)
    XCTAssertEqual(SettingsStore(defaults: defaults).current.repeatLimit, 10)
  }

  // MARK: - Catalog

  func testCatalogLoadMapsFieldsAndMarksItLoaded() async throws {
    let settings = SettingsStore(defaults: defaults)
    let places = makeService(settings: settings, catalog: Self.catalog([
      Self.entry(id: "a", extra: #""cuisine":"japonesa","lat":-23.5,"lng":-46.6,"externalLink":"https://x.test""#),
      Self.entry(id: "b", extra: #""category":"burger""#),
      Self.entry(id: "c", extra: ""),
    ]))

    try await places.loadCatalogIfNeeded()

    let loaded = try places.all()
    XCTAssertEqual(loaded.map(\.cuisine), [.japonesa, .hamburguer, .outros])
    XCTAssertEqual(loaded[0].latitude, -23.5)
    XCTAssertEqual(loaded[0].longitude, -46.6)
    XCTAssertEqual(loaded[0].links, ["https://x.test"])
    XCTAssertNil(loaded[0].neighborhood)
    XCTAssertNil(loaded[1].latitude)
    XCTAssertTrue(settings.current.catalogLoaded)
  }

  func testRepeatingTheLoadDoesNotDuplicateAndALoadedCatalogIsNotReadAgain() async throws {
    let settings = SettingsStore(defaults: defaults)
    let reads = OSAllocatedUnfairLock(initialState: 0)
    let data = Self.catalog([Self.entry(id: "a")])
    let places = makeService(settings: settings) {
      reads.withLock { $0 += 1 }
      return data
    }

    try await places.loadCatalogIfNeeded()
    try await places.loadCatalogIfNeeded()
    XCTAssertEqual(reads.withLock { $0 }, 1)

    settings.update { $0.catalogLoaded = false }
    try await places.loadCatalogIfNeeded()
    XCTAssertEqual(try places.all().count, 1)
  }

  func testInvalidCatalogWritesNothing() async throws {
    let invalid: [String: Data] = [
      "unreadable": Data("not json".utf8),
      "repeated id": Self.catalog([Self.entry(id: "a"), Self.entry(id: "a")]),
      "empty id": Self.catalog([Self.entry(id: "")]),
      "empty name": Self.catalog([#"{"id":"a","name":" "}"#]),
      "half coordinate": Self.catalog([Self.entry(id: "ok"), Self.entry(id: "a", extra: #""lat":-23.5"#)]),
      "out of range": Self.catalog([Self.entry(id: "a", extra: #""lat":-123.0,"lng":0"#)]),
    ]
    for (label, data) in invalid {
      let settings = SettingsStore(defaults: defaults)
      let places = makeService(settings: settings, catalog: data)

      do {
        try await places.loadCatalogIfNeeded()
        XCTFail("\(label) was accepted")
      } catch {
        XCTAssertEqual(error as? DataStoreError, .readFailed, label)
      }
      XCTAssertEqual(try places.all(), [], label)
      XCTAssertFalse(settings.current.catalogLoaded, label)
    }
  }

  func testFailedWriteLeavesTheCatalogUnloaded() async throws {
    struct DiskFull: Error {}
    let settings = SettingsStore(defaults: defaults)
    let store = try DataStore(applicationSupport: root, save: { _ in throw DiskFull() })
    let data = Self.catalog([Self.entry(id: "a")])
    let places = PlacesService(store: store, settings: settings, catalog: { data })

    do {
      try await places.loadCatalogIfNeeded()
      XCTFail("the write should fail")
    } catch {
      XCTAssertEqual(error as? DataStoreError, .writeFailed)
    }
    XCTAssertEqual(try places.all(), [])
    XCTAssertFalse(settings.current.catalogLoaded)
  }

  func testTheBundledCatalogLoadsEveryPlace() async throws {
    let places = PlacesService(
      store: try DataStore(applicationSupport: root), settings: SettingsStore(defaults: defaults))

    try await places.loadCatalogIfNeeded()

    XCTAssertEqual(try places.all().count, 115)
  }

  // MARK: - Recovery

  func testRecoveryRemovesOnlyTheV2FolderAndTheCatalogLoadsAgain() async throws {
    let settings = SettingsStore(defaults: defaults)
    let v1 = root.appendingPathComponent("default.store")
    try Data("v1".utf8).write(to: v1)
    let folder = root.appendingPathComponent("EscolheAiV2", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data("corrupted".utf8).write(to: folder.appendingPathComponent("EscolheAi.store"))
    settings.update { $0.catalogLoaded = true }

    try StoreRecovery.erase(applicationSupport: root, settings: settings)

    XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
    XCTAssertEqual(try Data(contentsOf: v1), Data("v1".utf8))
    XCTAssertFalse(settings.current.catalogLoaded)
    let data = Self.catalog([Self.entry(id: "a")])
    let places = PlacesService(
      store: try DataStore(applicationSupport: root), settings: settings, catalog: { data })
    try await places.loadCatalogIfNeeded()
    XCTAssertEqual(try places.all().map(\.id), ["a"])
  }

  // MARK: - Fixtures

  private func makeService(settings: SettingsStore, catalog: Data) -> PlacesService {
    makeService(settings: settings) { catalog }
  }

  private func makeService(
    settings: SettingsStore, catalog: @escaping @Sendable () throws -> Data
  ) -> PlacesService {
    PlacesService(store: try! DataStore(applicationSupport: root), settings: settings, catalog: catalog)
  }

  private static func entry(id: String, extra: String = "") -> String {
    #"{"id":"\#(id)","name":"Lugar \#(id)","city":"São Paulo"\#(extra.isEmpty ? "" : "," + extra)}"#
  }

  private static func catalog(_ entries: [String]) -> Data {
    Data(#"{"restaurants":[\#(entries.joined(separator: ","))]}"#.utf8)
  }
}
