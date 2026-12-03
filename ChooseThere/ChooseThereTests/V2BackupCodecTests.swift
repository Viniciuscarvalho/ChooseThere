//
//  V2BackupCodecTests.swift
//  ChooseThereTests
//
//  The schema 3 file: codec, validation and limits, and the frozen sample (BR24.5, BR24.6,
//  BR24.12, NFR1.33, NFR2.25, NFR9.35, NFR9.39).
//

import XCTest

@testable import ChooseThere

/// Documents shared by the backup tests.
enum BackupFixtures {
  static let base = Date(timeIntervalSince1970: 1_800_000_000)

  static func place(_ id: String, wantToGo: Bool = false) -> BackupDocument.Place {
    BackupDocument.Place(
      SavedPlace(
        id: id, name: "Lugar \(id)", cuisine: .italiana, category: "italian", tags: ["pizza"],
        address: "Rua \(id)", neighborhood: "Centro", city: "São Paulo", latitude: -23.5,
        longitude: -46.6, links: ["https://example.com/\(id)"], phone: "11", instagram: "@\(id)",
        wantToGo: wantToGo, origin: .manual, archived: false))
  }

  static func visit(_ id: String, placeId: String = "a", rating: Int = 4) -> BackupDocument.Visit {
    BackupDocument.Visit(
      PlaceVisit(
        id: id, restaurantId: placeId, restaurantName: "Lugar \(placeId)", latitude: -23.5,
        longitude: -46.6, cuisine: .italiana, tagsOfPlace: ["pizza"], date: base,
        recordedAt: base.addingTimeInterval(60), rating: rating, wouldReturn: .yes, matched: true,
        tags: [.demorou], comment: "ok", photo: nil))
  }

  static func document(
    places: [BackupDocument.Place] = [place("a")], visits: [BackupDocument.Visit] = [],
    pending: BackupDocument.Pending? = nil, settings: BackupDocument.Settings? = nil
  ) -> BackupDocument {
    BackupDocument(
      exportedAt: base, restaurants: places, visits: visits, pendingBora: pending,
      settings: settings)
  }

  static func json(_ object: [String: Any]) -> Data {
    try! JSONSerialization.data(withJSONObject: object)
  }
}

final class V2BackupCodecTests: XCTestCase {
  private func decode(_ object: [String: Any]) -> Result<BackupContent, ImportError> {
    BackupFileCodec.decode(BackupFixtures.json(object))
  }

  func testEncodeAndDecodeKeepEveryField() throws {
    let document = BackupFixtures.document(
      places: [BackupFixtures.place("a", wantToGo: true)],
      visits: [BackupFixtures.visit("v")],
      pending: BackupDocument.Pending(
        PendingBora(
          id: "p", restaurantId: "a", restaurantName: "Lugar a", latitude: 1, longitude: 2,
          address: "Rua", cuisine: .bar, createdAt: BackupFixtures.base)),
      settings: BackupDocument.Settings(AppSettings()))

    let data = try BackupFileCodec.encode(document)
    guard case .success(.current(let decoded)) = BackupFileCodec.decode(data) else {
      return XCTFail("did not decode as the current schema")
    }

    XCTAssertEqual(decoded, document)
    XCTAssertEqual(decoded.schemaVersion, 3)
  }

  func testTheEncodedKeysAreTheFrozenOnes() throws {
    let data = try BackupFileCodec.encode(
      BackupFixtures.document(visits: [BackupFixtures.visit("v")], pending: nil))
    let root = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    XCTAssertEqual(Set(root.keys), ["schemaVersion", "exportedAt", "restaurants", "visits"])
    let place = try XCTUnwrap((root["restaurants"] as? [[String: Any]])?.first)
    XCTAssertEqual(
      Set(place.keys),
      [
        "id", "name", "cuisine", "category", "tags", "address", "neighborhood", "city", "latitude",
        "longitude", "links", "phone", "instagram", "wantToGo", "origin", "archived",
      ])
    let visit = try XCTUnwrap((root["visits"] as? [[String: Any]])?.first)
    XCTAssertFalse(visit.keys.contains("photo"), "the file carries no photo (BR24.5)")
    XCTAssertEqual(
      Set(visit.keys),
      [
        "id", "restaurantId", "restaurantName", "latitude", "longitude", "cuisine", "tagsOfPlace",
        "date", "recordedAt", "rating", "wouldReturn", "matched", "tags", "comment",
      ])
  }

  func testFractionalSecondsSurviveTheRoundTrip() throws {
    var visit = BackupFixtures.visit("v")
    visit.recordedAt = Date(timeIntervalSince1970: 1_800_000_000.375)
    let data = try BackupFileCodec.encode(BackupFixtures.document(visits: [visit]))
    guard case .success(.current(let decoded)) = BackupFileCodec.decode(data) else {
      return XCTFail("did not decode")
    }
    XCTAssertEqual(decoded.visits.first?.recordedAt, visit.recordedAt)
  }

  func testSchemaVersionMissingOrNotAnIntegerIsInvalidFile() {
    let place: [[String: Any]] = [["id": "a", "name": "A"]]
    for version: Any? in [nil, "3", 3.5, true, [3], NSNull()] {
      var object: [String: Any] = ["restaurants": place]
      if let version { object["schemaVersion"] = version }
      XCTAssertEqual(decode(object), .failure(.invalidFile), "version \(String(describing: version))")
    }
    XCTAssertEqual(BackupFileCodec.decode(Data("[]".utf8)), .failure(.invalidFile))
    XCTAssertEqual(BackupFileCodec.decode(Data("not json".utf8)), .failure(.invalidFile))
    XCTAssertEqual(BackupFileCodec.decode(Data()), .failure(.invalidFile))
  }

  func testSchemaVersionBelowOneIsUnsupported() {
    XCTAssertEqual(decode(["schemaVersion": 0, "restaurants": []]), .failure(.unsupportedVersion))
    XCTAssertEqual(decode(["schemaVersion": -4, "restaurants": []]), .failure(.unsupportedVersion))
  }

  func testSchemasOneAndTwoGoToTheV1Format() throws {
    let v1: [String: Any] = [
      "createdAt": "2026-01-01T10:00:00Z",
      "restaurants": [
        [
          "id": "r1", "name": "Antigo", "category": "italian", "address": "Rua", "city": "São Paulo",
          "state": "SP", "tags": [], "notes": "", "lat": -23.5, "lng": -46.6, "isFavorite": true,
        ]
      ],
      "visits": [],
    ]
    for version in [1, 2] {
      var object = v1
      object["schemaVersion"] = version
      guard case .success(.legacy(let legacy)) = decode(object) else {
        return XCTFail("schema \(version) was not read as the v1 format")
      }
      XCTAssertEqual(legacy.restaurants.map(\.id), ["r1"])
    }
  }

  func testSchemaThreeOrNewerReadsKnownFieldsAndIgnoresTheRest() {
    for version in [3, 4, 99] {
      let object: [String: Any] = [
        "schemaVersion": version, "futuro": ["x": 1],
        "restaurants": [["id": "a", "name": "A", "novo": 1, "cuisine": "bar"]],
      ]
      guard case .success(.current(let document)) = decode(object) else {
        return XCTFail("version \(version) was not read")
      }
      XCTAssertEqual(document.restaurants.map(\.id), ["a"])
      XCTAssertEqual(document.restaurants.first?.cuisine, "bar")
    }
  }

  func testAFileWithNoItemsIsInvalid() throws {
    let empty = ["schemaVersion": 3, "restaurants": [], "visits": []] as [String: Any]
    guard case .success(let content) = decode(empty) else { return XCTFail("did not decode") }
    XCTAssertEqual(BackupValidator.validate(content, byteCount: 10), .invalidFile)

    // Settings alone have nothing to import.
    let onlySettings: [String: Any] = [
      "schemaVersion": 3, "settings": ["city": "Recife"],
    ]
    guard case .success(let second) = decode(onlySettings) else { return XCTFail("did not decode") }
    XCTAssertEqual(BackupValidator.validate(second, byteCount: 10), .invalidFile)
  }

  func testAPendingBoraAloneIsEnoughToImport() throws {
    let object: [String: Any] = [
      "schemaVersion": 3,
      "pendingBora": [
        "id": "p", "restaurantName": "Bora", "cuisine": "bar", "createdAt": "2026-11-01T10:00:00Z",
      ],
    ]
    guard case .success(let content) = decode(object) else { return XCTFail("did not decode") }
    XCTAssertNil(BackupValidator.validate(content, byteCount: 10))
  }

  func testAFutureCreationDateIsAccepted() throws {
    let document = BackupDocument(
      exportedAt: Date(timeIntervalSinceNow: 86_400 * 400), restaurants: [BackupFixtures.place("a")],
      visits: [], pendingBora: nil, settings: nil)
    let data = try BackupFileCodec.encode(document)
    guard case .success(let content) = BackupFileCodec.decode(data) else {
      return XCTFail("did not decode")
    }
    XCTAssertNil(BackupValidator.validate(content, byteCount: data.count))
  }

  func testLimitsAreEnforced() {
    func places(_ count: Int) -> BackupContent {
      .current(
        BackupFixtures.document(
          places: (0..<count).map { BackupFixtures.place("p\($0)") }))
    }
    func visits(_ count: Int) -> BackupContent {
      .current(
        BackupFixtures.document(visits: (0..<count).map { BackupFixtures.visit("v\($0)") }))
    }
    XCTAssertEqual(BackupLimits.maxBytes, 32 * 1024 * 1024)
    XCTAssertEqual(BackupLimits.maxPlaces, 2_000)
    XCTAssertEqual(BackupLimits.maxVisits, 40_000)

    XCTAssertNil(BackupValidator.validate(places(2_000), byteCount: 100))
    XCTAssertEqual(BackupValidator.validate(places(2_001), byteCount: 100), .tooLarge)
    XCTAssertNil(BackupValidator.validate(visits(40_000), byteCount: 100))
    XCTAssertEqual(BackupValidator.validate(visits(40_001), byteCount: 100), .tooLarge)
    XCTAssertEqual(
      BackupValidator.validate(places(1), byteCount: BackupLimits.maxBytes + 1), .tooLarge)
    XCTAssertEqual(BackupFileCodec.decode(Data(count: BackupLimits.maxBytes + 1)), .failure(.tooLarge))
  }

  func testTheLegacyFormatCountsAgainstTheLimitsToo() {
    let legacy = LegacyBackup(
      schemaVersion: 2, createdAt: .now,
      restaurants: (0...BackupLimits.maxPlaces).map {
        LegacyPlace(id: "r\($0)", name: "N", category: "", address: "", city: "", tags: [], lat: 0, lng: 0)
      }, visits: [])
    XCTAssertEqual(BackupValidator.validate(.legacy(legacy), byteCount: 10), .tooLarge)
  }

  func testCodecRunsOutsideTheMainActor() async throws {
    let data = try BackupFileCodec.encode(BackupFixtures.document(visits: [BackupFixtures.visit("v")]))
    let result = await Task.detached { () -> Bool in
      guard case .success(let content) = BackupFileCodec.decode(data) else { return false }
      return BackupValidator.validate(content, byteCount: data.count) == nil
    }.value
    XCTAssertTrue(result)
  }

  func testMessagesAreFixedAndHaveASymbol() {
    let secret = "Rua Secreta 77 Restaurante Segredo -23.5612"
    let errors: [ImportError] = [.invalidFile, .unsupportedVersion, .tooLarge]
    for error in errors {
      XCTAssertFalse(error.message.isEmpty)
      XCTAssertFalse(error.symbol.isEmpty)
      XCTAssertFalse(error.message.contains(secret))
      XCTAssertFalse(error.message.contains("\\("))
    }
    XCTAssertEqual(Set(errors.map(\.message)).count, errors.count, "each case says its own thing")
  }
}

final class V2BackupSchemaTests: XCTestCase {
  private func sample() throws -> Data {
    let bundle = Bundle(for: V2BackupSchemaTests.self)
    let url = try XCTUnwrap(
      bundle.url(forResource: "backup-schema3-sample", withExtension: "json"),
      "the sample file is not in the test bundle")
    return try Data(contentsOf: url)
  }

  private func date(_ text: String) throws -> Date {
    try Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text)
  }

  func testTheSampleIsReadFieldByField() throws {
    guard case .success(.current(let file)) = BackupFileCodec.decode(try sample()) else {
      return XCTFail("the sample did not decode as schema 3")
    }
    XCTAssertEqual(file.schemaVersion, 3)
    XCTAssertEqual(file.exportedAt, try date("2026-11-30T12:00:00.000Z"))

    let first = file.restaurants[0].saved
    XCTAssertEqual(
      first,
      SavedPlace(
        id: "place-1", name: "Casa do Sushi", cuisine: .japonesa, category: "japanese",
        tags: ["sushi", "ramen"], address: "Rua Augusta, 100", neighborhood: "Consolação",
        city: "São Paulo", latitude: -23.5505, longitude: -46.6333,
        links: ["https://example.com/sushi"], phone: "11999990000", instagram: "@casadosushi",
        wantToGo: true, origin: .catalog, archived: false))
    let archived = file.restaurants[1].saved
    XCTAssertTrue(archived.archived)
    XCTAssertEqual(archived.origin, .manual)
    XCTAssertEqual(archived.city, "Curitiba")
    XCTAssertNil(archived.latitude)

    let visit = file.visits[0].value
    XCTAssertEqual(visit.id, "visit-1")
    XCTAssertEqual(visit.restaurantName, "Casa do Sushi")
    XCTAssertEqual(visit.cuisine, .japonesa)
    XCTAssertEqual(visit.latitude, -23.5505)
    XCTAssertEqual(visit.date, try date("2026-11-20T00:00:00.000Z"))
    XCTAssertEqual(visit.recordedAt, try date("2026-11-20T22:30:15.250Z"))
    XCTAssertEqual(visit.rating, 5)
    XCTAssertEqual(visit.wouldReturn, .yes)
    XCTAssertEqual(visit.matched, true)
    XCTAssertEqual(visit.tags, [.comidaIncrivel, .demorou])
    XCTAssertEqual(visit.tagsOfPlace, ["sushi"])
    XCTAssertNil(visit.photo)
    XCTAssertEqual(file.visits[1].value.wouldReturn, WouldReturn.no)
    XCTAssertNil(file.visits[1].value.latitude)

    let pending = try XCTUnwrap(file.pendingBora).value
    XCTAssertEqual(pending.id, "bora-1")
    XCTAssertEqual(pending.restaurantId, "place-1")
    XCTAssertEqual(pending.createdAt, try date("2026-11-29T20:15:00.000Z"))

    let settings = try XCTUnwrap(file.settings)
    XCTAssertEqual(settings.city, "Curitiba")
    XCTAssertEqual(settings.lastSource, "nearby")
    XCTAssertEqual(settings.lastDistance, "km10")
    XCTAssertEqual(settings.lastCompany, "duo")
    XCTAssertEqual(settings.learningEnabled, false)
    XCTAssertEqual(settings.repeatLimit, 21)
    XCTAssertEqual(settings.onboardingDone, true)
    XCTAssertEqual(settings.v1NoticeSeen, true)
  }

  func testEncodingTheSampleAgainGivesTheSameContent() throws {
    guard case .success(.current(let file)) = BackupFileCodec.decode(try sample()) else {
      return XCTFail("the sample did not decode")
    }
    guard case .success(.current(let again)) = BackupFileCodec.decode(try BackupFileCodec.encode(file))
    else { return XCTFail("the round trip did not decode") }
    XCTAssertEqual(again, file)
  }

  func testTheSampleIsValid() throws {
    let data = try sample()
    guard case .success(let content) = BackupFileCodec.decode(data) else {
      return XCTFail("did not decode")
    }
    XCTAssertNil(BackupValidator.validate(content, byteCount: data.count))
  }
}
