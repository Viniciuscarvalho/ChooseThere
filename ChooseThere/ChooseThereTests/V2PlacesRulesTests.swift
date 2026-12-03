//
//  V2PlacesRulesTests.swift
//  ChooseThereTests
//
//  The list of Lugares and the list of Quero ir: order, search, one cuisine at a time
//  (BR16.1, BR19.4, NFR2.14).
//

import XCTest

@testable import ChooseThere

final class V2PlacesRulesTests: XCTestCase {
  private func place(
    _ id: String, _ name: String, _ cuisine: Cuisine = .bar, neighborhood: String? = nil,
    wantToGo: Bool = false, archived: Bool = false
  ) -> SavedPlace {
    SavedPlace(
      id: id, name: name, cuisine: cuisine, neighborhood: neighborhood, wantToGo: wantToGo,
      archived: archived)
  }

  private func names(_ places: [SavedPlace]) -> [String] { places.map(\.name) }

  // MARK: - Order (BR16.1)

  func testTheListIsAlphabeticalWithoutAccentOrCase() {
    let places = [
      place("1", "Zé"), place("2", "árabe"), place("3", "Ana"), place("4", "Éden"),
      place("5", "bar"),
    ]

    let listed = PlacesRules.list(places, query: PlaceListQuery())

    XCTAssertEqual(names(listed), ["Ana", "árabe", "bar", "Éden", "Zé"])
  }

  func testEqualNamesKeepAStableOrderById() {
    let listed = PlacesRules.list(
      [place("2", "Casa"), place("1", "casa")], query: PlaceListQuery())

    XCTAssertEqual(listed.map(\.id), ["1", "2"])
  }

  func testArchivedPlacesNeverAppear() {
    let listed = PlacesRules.list(
      [place("1", "A"), place("2", "B", archived: true)], query: PlaceListQuery())

    XCTAssertEqual(listed.map(\.id), ["1"])
  }

  // MARK: - Search and filter (BR16.1)

  func testSearchMatchesNameNeighborhoodAndCuisineName() {
    let places = [
      place("1", "Sushi Yassu", .japonesa, neighborhood: "Liberdade"),
      place("2", "Casa do Pão", .brunch, neighborhood: "Pinheiros"),
      place("3", "Bar Original", .bar, neighborhood: "Vila Madalena"),
    ]

    func found(_ text: String) -> [String] {
      PlacesRules.list(places, query: PlaceListQuery(text: text)).map(\.id)
    }

    XCTAssertEqual(found("YASSU"), ["1"], "by name, without case")
    XCTAssertEqual(found("pinheiros"), ["2"], "by neighborhood")
    XCTAssertEqual(found("japonesa"), ["1"], "by the name of the cuisine")
    XCTAssertEqual(found("pao"), ["2"], "without accent")
    XCTAssertEqual(found("  vila  "), ["3"], "trimmed")
    XCTAssertEqual(found(""), ["3", "2", "1"], "no text lists everything, in order")
  }

  func testOneCuisineFiltersAndAddsToTheSearch() {
    let places = [
      place("1", "Alfa", .bar), place("2", "Beta", .bar), place("3", "Alfa Sushi", .japonesa),
    ]

    XCTAssertEqual(
      PlacesRules.list(places, query: PlaceListQuery(cuisine: .bar)).map(\.id), ["1", "2"])
    XCTAssertEqual(
      PlacesRules.list(places, query: PlaceListQuery(text: "alfa", cuisine: .bar)).map(\.id),
      ["1"])
    XCTAssertEqual(
      PlacesRules.list(places, query: PlaceListQuery(text: "alfa")).map(\.id), ["1", "3"])
  }

  func testNothingMatchingGivesAnEmptyList() {
    let listed = PlacesRules.list(
      [place("1", "Alfa")], query: PlaceListQuery(text: "zzz"))

    XCTAssertEqual(listed, [])
  }

  func testTheQueryIsCleanOnlyWithoutTextAndCuisine() {
    XCTAssertTrue(PlaceListQuery().isClear)
    XCTAssertTrue(PlaceListQuery(text: "  ").isClear)
    XCTAssertFalse(PlaceListQuery(text: "a").isClear)
    XCTAssertFalse(PlaceListQuery(cuisine: .bar).isClear)
  }

  // MARK: - Quero ir (BR19.4)

  func testQueroIrListsOnlyTheMarkedOnesAlphabetically() {
    let places = [
      place("1", "Zeta", wantToGo: true), place("2", "Alfa"), place("3", "beta", wantToGo: true),
      place("4", "Gama", wantToGo: true, archived: true),
    ]

    XCTAssertEqual(names(PlacesRules.wantToGo(places)), ["beta", "Zeta"])
    XCTAssertEqual(PlacesRules.wantToGo([place("1", "A")]), [])
  }

  func testSortearDaquiIgnoresDistanceAndCravingsAndUsesTheList() {
    let filters = PlacesRules.wantToGoFilters

    XCTAssertTrue(filters.onlyWantToGo)
    XCTAssertEqual(filters.source, .myList)
    XCTAssertEqual(filters.distance, .any)
    XCTAssertNil(filters.includedCuisines)
    XCTAssertTrue(filters.excludedCuisines.isEmpty)
  }

  // MARK: - Volume (NFR2.14)

  func testFiveHundredPlacesAreListedAndSearchedFast() {
    let places = (0..<500).map {
      place("p\($0)", "Lugar \(($0 * 7919) % 500) é", Cuisine.allCases[$0 % 10])
    }

    let start = ContinuousClock.now
    let all = PlacesRules.list(places, query: PlaceListQuery())
    let searched = PlacesRules.list(places, query: PlaceListQuery(text: "lugar 4", cuisine: .bar))
    let elapsed = ContinuousClock.now - start

    XCTAssertEqual(all.count, 500)
    XCTAssertFalse(searched.isEmpty)
    XCTAssertLessThan(elapsed, .milliseconds(300), "listing took \(elapsed)")
  }
}
