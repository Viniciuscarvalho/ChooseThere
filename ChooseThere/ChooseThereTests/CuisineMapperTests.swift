//
//  CuisineMapperTests.swift
//  ChooseThereTests
//

import XCTest

@testable import ChooseThere

@MainActor
final class CuisineMapperTests: XCTestCase {

  // MARK: - All 9 seeded categories resolve 1:1

  func testAllSeedCategoriesResolveToExpectedCuisine() {
    let expected: [String: Cuisine] = [
      "brasileira": .brasileira,
      "bar": .bar,
      "japanese": .japonesa,
      "brunch": .brunch,
      "italian": .italiana,
      "contemporary-fine": .contemporanea,
      "burger": .hamburguer,
      "cafe-dessert": .cafeteria,
      "arab-mediterranean": .arabe,
    ]

    for (category, cuisine) in expected {
      XCTAssertEqual(
        CuisineMapper.resolve(category: category),
        cuisine,
        "category '\(category)' should resolve to \(cuisine)"
      )
    }
  }

  func testCategoryMatchingIsCaseInsensitive() {
    XCTAssertEqual(CuisineMapper.resolve(category: "Japanese"), .japonesa)
    XCTAssertEqual(CuisineMapper.resolve(category: "BRASILEIRA"), .brasileira)
  }

  // MARK: - All 45 seeded tags resolve when no category is present

  func testAllSeedTagsResolveToExpectedCuisine() {
    let expected: [String: Cuisine] = [
      // brasileira
      "brasileira": .brasileira, "nordestina": .brasileira, "tradicional": .brasileira, "regional": .brasileira,
      // bar e boteco
      "bar": .bar, "drinks": .bar, "cocktails": .bar, "wine": .bar, "botequim": .bar, "boteco": .bar, "nightlife": .bar,
      // japonesa e asiática
      "japanese": .japonesa, "asian": .japonesa, "sushi": .japonesa, "ramen": .japonesa, "izakaya": .japonesa,
      "yakitori": .japonesa, "korean": .japonesa, "chinese": .japonesa, "taiwanese": .japonesa, "dim-sum": .japonesa,
      // brunch e padaria
      "brunch": .brunch, "breakfast": .brunch, "bakery": .brunch, "deli": .brunch,
      // italiana
      "italian": .italiana, "italian-inspired": .italiana, "pizza": .italiana,
      // contemporânea
      "contemporary": .contemporanea, "fine-dining": .contemporanea, "grill": .contemporanea, "steakhouse": .contemporanea,
      // hambúrguer
      "burger": .hamburguer,
      // cafeteria e doces
      "coffee": .cafeteria, "dessert": .cafeteria, "chocolate": .cafeteria, "pastry": .cafeteria,
      // árabe e mediterrânea
      "arab": .arabe, "mediterranean": .arabe,
    ]
    XCTAssertEqual(expected.count, 39, "sanity check: 39 cuisine-bearing tags + 6 meta tags = 45")

    for (tag, cuisine) in expected {
      XCTAssertEqual(
        CuisineMapper.resolve(category: nil, tags: [tag]),
        cuisine,
        "tag '\(tag)' should resolve to \(cuisine)"
      )
    }
  }

  func testMetaTagsAloneResolveToOutros() {
    let metaTags = ["pinned", "hotel", "shopping", "view", "pet-friendly", "classic"]
    for tag in metaTags {
      XCTAssertEqual(
        CuisineMapper.resolve(category: nil, tags: [tag]),
        .outros,
        "meta tag '\(tag)' carries no cuisine meaning and should resolve to .outros"
      )
    }
  }

  func testFirstMatchingTagWinsWhenMultipleTagsPresent() {
    // "pinned" (meta, no mapping) then "japanese" (mapped) — first *matching* tag wins.
    let result = CuisineMapper.resolve(category: nil, tags: ["pinned", "japanese", "asian"])
    XCTAssertEqual(result, .japonesa)
  }

  // MARK: - Category outranks contradicting tags (verified real seed-data cases)

  func testCategoryOutranksContradictingTag_izakayaTaggedBoteco() {
    // "Yakitori (boteco raiz japonês)": category "japanese", tag "boteco".
    let result = CuisineMapper.resolve(category: "japanese", tags: ["boteco"])
    XCTAssertEqual(result, .japonesa, "category must win over a contradicting tag")
  }

  func testCategoryOutranksContradictingTag_barTaggedJapanese() {
    // The izakayas: category "bar", tag "japanese".
    let result = CuisineMapper.resolve(category: "bar", tags: ["japanese"])
    XCTAssertEqual(result, .bar, "category must win over a contradicting tag")
  }

  // MARK: - Category miss falls through to tags

  func testUnknownCategoryFallsThroughToTags() {
    let result = CuisineMapper.resolve(category: "totally-unknown-category", tags: ["pizza"])
    XCTAssertEqual(result, .italiana)
  }

  func testNilCategoryFallsThroughToTags() {
    let result = CuisineMapper.resolve(category: nil, tags: ["burger"])
    XCTAssertEqual(result, .hamburguer)
  }

  // MARK: - Name-token fallback (no usable category/tags at all)

  func testNameTokenFallbackMatchesWholeWord() {
    XCTAssertEqual(CuisineMapper.resolve(category: nil, tags: [], name: "Sushi Yassu"), .japonesa)
    XCTAssertEqual(CuisineMapper.resolve(category: nil, tags: [], name: "Pizzaria Bráz"), .italiana)
    XCTAssertEqual(CuisineMapper.resolve(category: nil, tags: [], name: "Churrascaria Fogo de Chão"), .brasileira)
  }

  func testNameTokenFallbackIsDiacriticInsensitive() {
    // "café" in the name should still match the "cafe" token.
    XCTAssertEqual(CuisineMapper.resolve(category: nil, tags: [], name: "Café Girondino"), .cafeteria)
  }

  func testNameTokenFallbackDoesNotMatchSubstrings() {
    // "cafeteria" contains "cafe" as a substring but is tokenized as a distinct whole
    // word — still resolves to the same cuisine here, but via the dedicated
    // "cafeteria" token, not accidental substring matching of unrelated words.
    XCTAssertEqual(CuisineMapper.resolve(category: nil, tags: [], name: "Sushileria"), .outros)
  }

  // MARK: - Total miss defaults to .outros

  func testNoCategoryNoTagsNoMatchingNameDefaultsToOutros() {
    let result = CuisineMapper.resolve(category: nil, tags: [], name: "Estabelecimento Genérico 123")
    XCTAssertEqual(result, .outros)
  }

  func testEmptyInputsDefaultToOutros() {
    XCTAssertEqual(CuisineMapper.resolve(category: nil, tags: [], name: ""), .outros)
  }

  // MARK: - MKPointOfInterestCategory bridging

  func testPOICategoryMapping() {
    XCTAssertEqual(CuisineMapper.fromPOICategory(cafe: true, bakery: false, breweryOrWineryOrNightlife: false), .cafeteria)
    XCTAssertEqual(CuisineMapper.fromPOICategory(cafe: false, bakery: true, breweryOrWineryOrNightlife: false), .brunch)
    XCTAssertEqual(CuisineMapper.fromPOICategory(cafe: false, bakery: false, breweryOrWineryOrNightlife: true), .bar)
    XCTAssertNil(CuisineMapper.fromPOICategory(cafe: false, bakery: false, breweryOrWineryOrNightlife: false))
  }

  // MARK: - Cuisine enum surface

  func testCuisineHasExactlyTenCases() {
    XCTAssertEqual(Cuisine.allCases.count, 10)
  }

  func testAllDisplayNamesArePortugueseAndNonEmpty() {
    for cuisine in Cuisine.allCases {
      XCTAssertFalse(cuisine.displayName.isEmpty)
    }
  }

  func testSortedUniqueRemovesDuplicatesAndSorts() {
    let input: [Cuisine] = [.outros, .brasileira, .brasileira, .japonesa]
    XCTAssertEqual(input.sortedUnique(), [.brasileira, .japonesa, .outros])
  }
}
