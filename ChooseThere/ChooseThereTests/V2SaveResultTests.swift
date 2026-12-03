//
//  V2SaveResultTests.swift
//  ChooseThereTests
//
//  "Salvar" an Apple Maps result, the links of the result and the data it shows
//  (BR13.1, BR13.2, BR15.1, NFR1.16, NFR9.18).
//

import SwiftData
import XCTest

@testable import ChooseThere

@MainActor
final class V2SaveResultTests: XCTestCase {
  private var root: URL!
  private var suiteName: String!
  private var defaults: UserDefaults!

  override func setUp() async throws {
    try await super.setUp()
    suiteName = "V2SaveResultTests-\(UUID().uuidString)"
    defaults = UserDefaults(suiteName: suiteName)
    root = FileManager.default.temporaryDirectory.appendingPathComponent(suiteName, isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  }

  override func tearDown() async throws {
    defaults.removePersistentDomain(forName: suiteName)
    try? FileManager.default.removeItem(at: root)
    try await super.tearDown()
  }

  // MARK: - Save (BR15.1)

  func testSavingAMapsResultAddsItToTheListWithTheMapsOrigin() throws {
    let places = try makePlaces()
    var result = snapshot("Casa Nova", cuisine: .italiana)
    result.address = "Rua A, 10"

    let saved = try places.saveResult(result)
    let all = try places.all()

    XCTAssertEqual(all, [saved])
    XCTAssertEqual(saved.name, "Casa Nova")
    XCTAssertEqual(saved.origin, .nearby)
    XCTAssertEqual(saved.cuisine, .italiana)
    XCTAssertEqual(saved.address, "Rua A, 10")
    XCTAssertEqual(saved.latitude, result.latitude)
    XCTAssertFalse(saved.archived)
    XCTAssertFalse(saved.id.isEmpty)
  }

  func testSavingTheSamePlaceAgainDoesNotDuplicateIt() throws {
    let places = try makePlaces()

    let first = try places.saveResult(snapshot("Casa Nova"))
    let again = try places.saveResult(snapshot("CASA NOVA - Centro", offset: 0.0004))

    XCTAssertEqual(again.id, first.id)
    XCTAssertEqual(try places.all().count, 1)
  }

  func testAPlaceAlreadyOnTheListIsNotAddedAgain() throws {
    let places = try makePlaces()
    try places.save(
      SavedPlace(
        id: "z", name: "Casa Nova", cuisine: .bar, latitude: here.latitude,
        longitude: here.longitude))

    let saved = try places.saveResult(snapshot("Casa Nova"))

    XCTAssertEqual(saved.id, "z")
    XCTAssertEqual(try places.all().count, 1)
  }

  func testAVisitedPlaceKeepsTheIdOfItsVisits() throws {
    let places = try makePlaces()
    var visited = snapshot("Bar do Chico")
    visited.restaurantId = "old"

    let saved = try places.saveResult(visited)

    XCTAssertEqual(saved.id, "old")
  }

  func testAFailedSaveChangesNothingAndSaysSo() throws {
    struct DiskFull: Error {}
    var fails = false
    let store = try DataStore(
      applicationSupport: root, save: { context in
        if fails { throw DiskFull() }
        try context.save()
      })
    let places = PlacesService(
      store: store, settings: SettingsStore(defaults: defaults), catalog: { Data() })
    _ = try places.saveResult(snapshot("Primeiro"))

    fails = true
    XCTAssertThrowsError(try places.saveResult(snapshot("Outro", offset: 0.05))) {
      XCTAssertEqual($0 as? ChooseThere.DataStoreError, .writeFailed)
    }
    fails = false

    XCTAssertEqual(try places.all().map(\.name), ["Primeiro"])
  }

  // MARK: - Links (BR13.1)

  func testOnlyHttpsTelAndTheInstagramProfileAreAccepted() {
    XCTAssertEqual(LinkRules.webURL("https://bar.example/menu")?.absoluteString, "https://bar.example/menu")
    for dangerous in [
      "http://bar.example", "javascript:alert(1)", "file:///etc/passwd", "data:text/html,x",
      "sms:+5511999999999", "maps://?q=x", "https://", "bar.example", "", "  ",
      "https://bar.example/\u{0}x",
    ] {
      XCTAssertNil(LinkRules.webURL(dangerous), dangerous)
    }

    XCTAssertEqual(LinkRules.phoneURL("(11) 99999-1234")?.absoluteString, "tel:11999991234")
    XCTAssertEqual(LinkRules.phoneURL("+55 11 3333-4444")?.absoluteString, "tel:+551133334444")
    XCTAssertNil(LinkRules.phoneURL("ligue já"))
    XCTAssertNil(LinkRules.phoneURL("12"))

    XCTAssertEqual(LinkRules.instagramURL("@bar.do_ze")?.absoluteString, "https://www.instagram.com/bar.do_ze")
    XCTAssertEqual(
      LinkRules.instagramURL("https://instagram.com/bar.do_ze/")?.absoluteString,
      "https://www.instagram.com/bar.do_ze")
    for wrong in [
      "https://evil.example/instagram.com/x", "http://instagram.com/x", "a b", "x/y", "@", "",
      "https://instagram.com/x/../y", String(repeating: "a", count: 31),
    ] {
      XCTAssertNil(LinkRules.instagramURL(wrong), wrong)
    }
  }

  func testTheResultShowsOnlyTheLinksThatAreFilledAndSafe() {
    var place = SavedPlace(id: "a", name: "Casa A", cuisine: .bar)
    XCTAssertEqual(ResultDetails(place: place, position: nil, travel: nil).links, [])

    place.links = ["https://bar.example", "javascript:alert(1)", "tel:+551133334444"]
    place.phone = "(11) 99999-1234"
    place.instagram = "@casa.a"
    let kinds = ResultDetails(place: place, position: nil, travel: nil).links.map(\.kind)

    XCTAssertEqual(kinds, [.site, .phone, .phone, .instagram])
    XCTAssertEqual(
      ResultDetails(place: place, position: nil, travel: nil).links.last?.title, "Ver no Instagram")
  }

  // MARK: - What the result shows (BR13.2)

  func testWithoutTravelTimeOnlyTheDistanceShowsAndWithoutPositionNothing() {
    let candidate = DrawCandidate(
      id: "m", result: snapshot("Casa Nova", cuisine: .italiana, offset: 0.01), source: .nearby,
      saved: false)

    let noTravel = ResultDetails(candidate: candidate, position: here, travel: nil)
    let withTravel = ResultDetails(
      candidate: candidate, position: here, travel: TravelTime(minutes: 5, mode: .walking))
    let noPosition = ResultDetails(candidate: candidate, position: nil, travel: nil)

    XCTAssertEqual(noTravel.distanceLine, "1,1 km")
    XCTAssertEqual(withTravel.distanceLine, "1,1 km · 5 min a pé")
    XCTAssertNil(noPosition.distanceLine)
    XCTAssertEqual(noTravel.sourceLine, "Perto de mim · Italiana")
  }

  // MARK: - Fixtures

  private let here = Coordinate(latitude: -23.5503, longitude: -46.6339)

  private func makePlaces() throws -> PlacesService {
    PlacesService(
      store: try DataStore(applicationSupport: root), settings: SettingsStore(defaults: defaults),
      catalog: { Data() })
  }

  private func snapshot(_ name: String, cuisine: Cuisine = .outros, offset: Double = 0)
    -> PlaceSnapshot
  {
    PlaceSnapshot(
      name: name, latitude: here.latitude + offset, longitude: here.longitude, cuisine: cuisine)
  }
}
