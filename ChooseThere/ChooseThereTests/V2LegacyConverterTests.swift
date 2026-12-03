//
//  V2LegacyConverterTests.swift
//  ChooseThereTests
//
//  The v1 backup, converted to the v2 model (BR24.8, BR24.9, NFR9.40).
//

import XCTest

@testable import ChooseThere

final class V2LegacyConverterTests: XCTestCase {
  private let visitId = UUID(uuidString: "0F8FAD5B-D9CB-469F-A165-70867728950E")!

  private func legacy(
    places: [[String: Any]], visits: [[String: Any]] = [], version: Int = 2
  ) throws -> LegacyBackup {
    let object: [String: Any] = [
      "schemaVersion": version, "createdAt": "2026-03-01T10:00:00Z", "restaurants": places,
      "visits": visits,
    ]
    guard case .success(.legacy(let backup)) = BackupFileCodec.decode(BackupFixtures.json(object))
    else {
      XCTFail("not read as the v1 format")
      throw ImportError.invalidFile
    }
    return backup
  }

  private func place(_ extra: [String: Any] = [:]) -> [String: Any] {
    var base: [String: Any] = [
      "id": "r1", "name": "Pizzaria Velha", "category": "italian", "address": "Rua A, 1",
      "city": "Campinas", "state": "SP", "tags": ["pizza", "classic"], "notes": "boa",
      "lat": -22.9, "lng": -47.06, "isFavorite": true,
    ]
    base.merge(extra) { $1 }
    return base
  }

  private func visit(_ extra: [String: Any] = [:]) -> [String: Any] {
    var base: [String: Any] = [
      "id": visitId.uuidString, "restaurantId": "r1", "dateVisited": "2026-02-10T20:00:00Z",
      "rating": 4, "tags": ["Voltaria", "Demorou", "Inventada"], "note": "gostei", "isMatch": true,
      "wouldReturn": true,
    ]
    base.merge(extra) { $1 }
    return base
  }

  private func convert(_ backup: LegacyBackup, local: [SavedPlace] = []) -> LegacyConverter.Converted {
    LegacyConverter.convert(backup, localPlaces: local)
  }

  // MARK: - Places

  func testAPlaceIsConvertedFieldByField() throws {
    let result = convert(
      try legacy(
        places: [
          place([
            "externalLink": "https://a.example", "tripAdvisorURL": "https://t.example",
            "iFoodURL": "https://i.example", "ride99URL": "https://r.example",
            "origin": "manual", "isArchived": true,
          ])
        ]))
    let converted = try XCTUnwrap(result.document.restaurants.first).saved

    XCTAssertEqual(converted.id, "r1")
    XCTAssertEqual(converted.name, "Pizzaria Velha")
    XCTAssertEqual(converted.address, "Rua A, 1")
    XCTAssertEqual(converted.city, "Campinas")
    XCTAssertEqual(converted.latitude, -22.9)
    XCTAssertEqual(converted.longitude, -47.06)
    XCTAssertEqual(converted.category, "italian")
    XCTAssertEqual(converted.tags, ["pizza", "classic"])
    XCTAssertEqual(converted.cuisine, .italiana)
    XCTAssertNil(converted.neighborhood)
    XCTAssertEqual(
      converted.links,
      ["https://a.example", "https://t.example", "https://i.example", "https://r.example"])
    XCTAssertNil(converted.phone)
    XCTAssertNil(converted.instagram)
    XCTAssertTrue(converted.wantToGo)
    XCTAssertEqual(converted.origin, .manual)
    XCTAssertTrue(converted.archived)
  }

  func testMissingOriginAndArchiveFlagTakeTheDefaults() throws {
    let converted = try XCTUnwrap(
      convert(try legacy(places: [place(["isFavorite": false])])).document.restaurants.first
    ).saved
    XCTAssertEqual(converted.origin, .catalog)
    XCTAssertFalse(converted.archived)
    XCTAssertFalse(converted.wantToGo)
    XCTAssertTrue(converted.links.isEmpty)
  }

  func testTheFilesCuisineWinsWhenItIsAKnownValue() throws {
    let known = try XCTUnwrap(
      convert(try legacy(places: [place(["cuisine": "arabe"])])).document.restaurants.first)
    XCTAssertEqual(known.saved.cuisine, .arabe)

    // An unknown value falls back to the v1 map: category "italian" is Italian.
    let unknown = try XCTUnwrap(
      convert(try legacy(places: [place(["cuisine": "marciana"])])).document.restaurants.first)
    XCTAssertEqual(unknown.saved.cuisine, .italiana)
  }

  // MARK: - Visits

  func testAVisitIsConvertedFieldByField() throws {
    let result = convert(try legacy(places: [place()], visits: [visit()]))
    let converted = try XCTUnwrap(result.document.visits.first).value

    XCTAssertEqual(converted.id, "0F8FAD5B-D9CB-469F-A165-70867728950E")
    XCTAssertEqual(converted.restaurantId, "r1")
    XCTAssertEqual(converted.date, converted.recordedAt)
    XCTAssertEqual(converted.rating, 4)
    XCTAssertEqual(converted.wouldReturn, .yes)
    XCTAssertEqual(converted.matched, true)
    XCTAssertEqual(converted.comment, "gostei")
    XCTAssertEqual(converted.restaurantName, "Pizzaria Velha")
    XCTAssertEqual(converted.cuisine, .italiana)
    XCTAssertEqual(converted.tagsOfPlace, ["pizza", "classic"])
    XCTAssertEqual(converted.latitude, -22.9)
    XCTAssertEqual(converted.longitude, -47.06)
    XCTAssertNil(converted.photo)
    XCTAssertEqual(result.removedPlaceVisits, 0)
  }

  func testWouldReturnFalseBecomesNoAndMatchFalseStaysFalse() throws {
    let converted = try XCTUnwrap(
      convert(try legacy(places: [place()], visits: [visit(["wouldReturn": false, "isMatch": false])]))
        .document.visits.first
    ).value
    XCTAssertEqual(converted.wouldReturn, WouldReturn.no)
    XCTAssertEqual(converted.matched, false)
  }

  func testTagsKeepOnlyTheOnesTheV2Knows() throws {
    let tags = [
      "Voltaria", "Bom custo-benefício", "Ambiente agradável", "Atendimento excelente",
      "Comida incrível", "Demorou", "Decepcionante", "Outra",
    ]
    let converted = try XCTUnwrap(
      convert(try legacy(places: [place()], visits: [visit(["tags": tags])])).document.visits.first
    ).value
    XCTAssertEqual(
      converted.tags,
      [
        .bomCustoBeneficio, .ambienteAgradavel, .atendimentoExcelente, .comidaIncrivel, .demorou,
        .decepcionante,
      ])
  }

  func testAVisitTakesThePlaceFromTheAppWhenTheFileHasNone() throws {
    let local = SavedPlace(
      id: "r1", name: "Já no app", cuisine: .bar, tags: ["bar"], latitude: -1, longitude: -2)
    let result = convert(try legacy(places: [], visits: [visit()]), local: [local])
    let converted = try XCTUnwrap(result.document.visits.first).value
    XCTAssertEqual(converted.restaurantName, "Já no app")
    XCTAssertEqual(converted.cuisine, .bar)
    XCTAssertEqual(converted.latitude, -1)
    XCTAssertEqual(result.removedPlaceVisits, 0)
  }

  func testAVisitWhosePlaceIsNowhereBecomesARemovedPlace() throws {
    let result = convert(
      try legacy(places: [], visits: [visit(["restaurantId": "sumiu"])]))
    let converted = try XCTUnwrap(result.document.visits.first).value

    XCTAssertEqual(converted.restaurantName, "Lugar removido")
    XCTAssertEqual(converted.cuisine, .outros)
    XCTAssertTrue(converted.tagsOfPlace.isEmpty)
    XCTAssertNil(converted.latitude)
    XCTAssertNil(converted.longitude)
    XCTAssertEqual(converted.restaurantId, "sumiu")
    XCTAssertEqual(converted.rating, 4)
    XCTAssertEqual(result.removedPlaceVisits, 1)
  }

  /// Fix 3: "Substituir" erases the local places, so only the file's decide a visit's place.
  func testAReplaceNeverUsesTheLocalPlacesForAVisitWhosePlaceTheFileLacks() throws {
    let local = SavedPlace(id: "r1", name: "Local", cuisine: .bar, latitude: -1, longitude: -2)
    let result = convert(try legacy(places: [], visits: [visit()]), local: [local])

    XCTAssertEqual(try XCTUnwrap(result.document.visits.first).value.restaurantName, "Local")
    XCTAssertEqual(result.removedPlaceVisits, 0, "merge keeps the local place")

    let replaced = try XCTUnwrap(result.replaceDocument.visits.first).value
    XCTAssertEqual(replaced.restaurantName, "Lugar removido")
    XCTAssertEqual(replaced.cuisine, .outros)
    XCTAssertNil(replaced.latitude)
    XCTAssertEqual(result.removedPlaceVisitsOnReplace, 1)
  }

  func testWithoutLocalPlacesTheReplaceAndMergeAgree() throws {
    let result = convert(try legacy(places: [place()], visits: [visit(["restaurantId": "sumiu"])]))
    XCTAssertEqual(result.replaceDocument, result.document)
    XCTAssertEqual(result.removedPlaceVisitsOnReplace, result.removedPlaceVisits)
    XCTAssertEqual(result.removedPlaceVisits, 1)
  }

  func testNothingIsInvented() throws {
    let converted = try XCTUnwrap(
      convert(try legacy(places: [place()], visits: [visit(["note": NSNull(), "tags": []])]))
        .document.visits.first
    ).value
    XCTAssertNil(converted.comment)
    XCTAssertTrue(converted.tags.isEmpty)
    XCTAssertNil(converted.photo)
  }

  func testAV2BackupKeepsTheNameCuisineAndPositionOfARemovedPlace() throws {
    let visit = BackupFixtures.visit("v", placeId: "sumiu")
    let data = try BackupFileCodec.encode(
      BackupFixtures.document(places: [BackupFixtures.place("a")], visits: [visit]))
    guard case .success(.current(let document)) = BackupFileCodec.decode(data) else {
      return XCTFail("did not decode")
    }
    let kept = try XCTUnwrap(document.visits.first).value
    XCTAssertEqual(kept.restaurantName, "Lugar sumiu")
    XCTAssertEqual(kept.cuisine, .italiana)
    XCTAssertEqual(kept.latitude, -23.5)
  }

  func testConversionRunsOutsideTheMainActor() async throws {
    let backup = try legacy(places: [place()], visits: [visit()])
    let count = await Task.detached {
      LegacyConverter.convert(backup, localPlaces: []).document.visits.count
    }.value
    XCTAssertEqual(count, 1)
  }
}

final class V2LegacyCuisineTests: XCTestCase {
  /// The map was ported by value; this keeps it the same as the v1 one.
  func testItAgreesWithTheV1MapOnATable() {
    let categories: [String?] = [
      nil, "brasileira", "bar", "japanese", "brunch", "italian", "contemporary-fine", "burger",
      "cafe-dessert", "arab-mediterranean", "ITALIAN", "desconhecida",
    ]
    let tagSets: [[String]] = [
      [], ["sushi"], ["pizza", "classic"], ["coffee"], ["drinks", "japanese"], ["view", "pinned"],
      ["MEDITERRANEAN"], ["boteco"], ["korean"], ["bakery"], ["fine-dining"], ["burger"],
    ]
    let names = ["", "Sushi Zen", "Pizzaria do Zé", "Padaria São João", "Café Central", "Lugar", "Sírio e Libanês", "Boteco do Pub"]

    for category in categories {
      for tags in tagSets {
        for name in names {
          XCTAssertEqual(
            LegacyCuisine.resolve(category: category, tags: tags, name: name).rawValue,
            CuisineMapper.resolve(category: category, tags: tags, name: name).rawValue,
            "\(String(describing: category)) \(tags) \(name)")
        }
      }
    }
  }
}
