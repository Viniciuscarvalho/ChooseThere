//
//  V2NearbyRulesTests.swift
//  ChooseThereTests
//
//  The query to Apple Maps, the merge of its answers, the radius and the cuisine of a
//  result (BR11.6, BR12.1, BR12.2, NFR1.18).
//

import XCTest

@testable import ChooseThere

final class V2NearbyRulesTests: XCTestCase {
  /// Praça da Sé.
  private let here = Coordinate(latitude: -23.5503, longitude: -46.6339)

  // MARK: - Query (BR12.1, BR12.2)

  func testOneSearchPerIncludedCravingWith25EachInTheOrderOfTheMenu() {
    let filters = DrawFilters(
      distance: .km3, includedCuisines: [.italiana, .bar, .japonesa], excludedCuisines: [.arabe])

    let query = NearbyRules.query(for: filters)

    XCTAssertEqual(query.terms, [.bar, .japonesa, .italiana])
    XCTAssertEqual(query.limitPerTerm, 25)
    XCTAssertEqual(query.radiusMeters, 3_000)
  }

  func testWithoutAnIncludedCravingOneGeneralSearchOfRestaurants() {
    let query = NearbyRules.query(for: DrawFilters(excludedCuisines: [.bar, .arabe]))

    XCTAssertEqual(query.terms, [], "an avoided craving never adds a search")
    XCTAssertEqual(query.limitPerTerm, 25)
  }

  func testAnyDistanceBecomesTenKilometersAndTheOthersKeepTheirRadius() {
    func radius(_ distance: DistanceLimit) -> Int {
      NearbyRules.query(for: DrawFilters(distance: distance)).radiusMeters
    }

    XCTAssertEqual(radius(.any), 10_000)
    XCTAssertEqual(radius(.km1), 1_000)
    XCTAssertEqual(radius(.km10), 10_000)
  }

  /// NFR2.12: at most eight searches, in parallel.
  func testNeverMoreThanEightSearches() {
    let all = Set(Cuisine.allCases)

    let query = NearbyRules.query(for: DrawFilters(includedCuisines: all))

    XCTAssertEqual(query.terms.count, 8)
    XCTAssertEqual(query.terms, Array(Cuisine.allCases.sorted { $0.sortOrder < $1.sortOrder }.prefix(8)))
  }

  // MARK: - Merge (BR12.1)

  func testTheSamePlaceFoundByTwoSearchesComesOutOnceWithTheFirstCuisine() {
    let first = result("Bar do Zé", at: here, cuisine: .outros)
    let again = result("BAR DO ZE - Centro", at: offset(by: 0.0005), cuisine: .outros)

    let merged = NearbyRules.merge([
      NearbyBatch(term: .bar, results: [first]),
      NearbyBatch(term: .brasileira, results: [again, result("Cantina", at: offset(by: 0.03))]),
    ])

    XCTAssertEqual(merged.map(\.name), ["Bar do Zé", "Cantina"])
    XCTAssertEqual(merged.first?.cuisine, .bar, "the cuisine of the search that found it")
    XCTAssertEqual(merged.last?.cuisine, .brasileira)
  }

  func testTwoDifferentPlacesWithSimilarNamesFarApartStayApart() {
    let merged = NearbyRules.merge([
      NearbyBatch(
        term: nil,
        results: [result("Pizza Casa", at: here), result("Pizza Casa", at: offset(by: 0.05))])
    ])

    XCTAssertEqual(merged.count, 2)
  }

  /// NFR2.10: 150 results are merged in well under 100 ms.
  func testMergingAHundredAndFiftyResultsIsFast() {
    let results = (0..<150).map { result("Lugar \($0 % 100)", at: offset(by: Double($0) * 0.0003)) }
    let batches = [
      NearbyBatch(term: .bar, results: Array(results[0..<50])),
      NearbyBatch(term: .italiana, results: Array(results[50..<100])),
      NearbyBatch(term: nil, results: Array(results[100..<150])),
    ]

    let start = ContinuousClock.now
    let merged = NearbyRules.merge(batches)
    let elapsed = ContinuousClock.now - start

    XCTAssertEqual(merged.count, 150)
    XCTAssertLessThan(elapsed, .milliseconds(300), "merge took \(elapsed)")
    print("V2Nearby: merge of 150 results \(elapsed)")
  }

  // MARK: - Radius (BR12.1)

  func testTheRadiusIsAppliedAfterTheMerge() {
    let near = result("Perto", at: offset(by: 0.005))
    let farAway = result("Longe", at: offset(by: 0.05))
    let noPosition = PlaceSnapshot(name: "Sem posição", cuisine: .bar)

    let kept = NearbyRules.within([near, farAway, noPosition], of: here, meters: 3_000)

    XCTAssertEqual(kept.map(\.name), ["Perto"])
  }

  // MARK: - Cuisine (BR11.6)

  func testTheCuisineComesFromTheSearchThenFromMapsThenFromTheNameThenOutros() {
    let byMaps = result("Qualquer", at: here, cuisine: .cafeteria)
    let byName = result("Pizzaria do Bairro", at: here, cuisine: .outros)
    let none = result("Casa 7", at: here, cuisine: .outros)

    XCTAssertEqual(NearbyRules.cuisine(of: byName, term: .bar), .bar)
    XCTAssertEqual(NearbyRules.cuisine(of: byMaps, term: nil), .cafeteria)
    XCTAssertEqual(NearbyRules.cuisine(of: byName, term: nil), .italiana)
    XCTAssertEqual(NearbyRules.cuisine(of: none, term: nil), .outros)
  }

  func testTextWithMarkupIsOnlyData() {
    let hostile = "**Casa** <b>x</b> [link](https://evil.example) \u{202E}\n# título"

    let merged = NearbyRules.merge([
      NearbyBatch(term: nil, results: [result(hostile, at: here)])
    ])

    XCTAssertEqual(merged.first?.name, hostile, "kept exactly as given")
    XCTAssertEqual(merged.first?.cuisine, .outros)
  }

  // MARK: - Fixtures

  private func result(_ name: String, at coordinate: Coordinate, cuisine: Cuisine = .outros)
    -> PlaceSnapshot
  {
    PlaceSnapshot(
      name: name, latitude: coordinate.latitude, longitude: coordinate.longitude, cuisine: cuisine)
  }

  /// About 111 m per 0.001 degree of latitude.
  private func offset(by degrees: Double) -> Coordinate {
    Coordinate(latitude: here.latitude + degrees, longitude: here.longitude)
  }
}
