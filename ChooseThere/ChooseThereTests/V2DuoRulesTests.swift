//
//  V2DuoRulesTests.swift
//  ChooseThereTests
//
//  The pure rules of the two-person mode: combining the marks, the fixed texts and the
//  privacy cover (BR23.4, BR23.5, BR23.7).
//

import SwiftUI
import XCTest

@testable import ChooseThere

final class V2DuoRulesTests: XCTestCase {
  private let base = DrawFilters(source: .myList, distance: .km3)

  private func marks(_ included: Set<Cuisine> = [], _ excluded: Set<Cuisine> = []) -> DuoMarks {
    DuoMarks(included: included, excluded: excluded)
  }

  private func combine(_ first: DuoMarks, _ second: DuoMarks, base: DrawFilters? = nil) -> DuoResult {
    DuoCombining.filters(first: first, second: second, base: base ?? self.base)
  }

  // MARK: - DuoMarks

  func testMarkingACuisineAsVetoedRemovesItFromTheIncludedAndTheOtherWayAround() {
    var mine = DuoMarks()
    mine.toggle(.bar)
    XCTAssertEqual(mine.state(of: .bar), .included)
    mine.toggle(.bar)
    XCTAssertEqual(mine.state(of: .bar), .excluded)
    XCTAssertFalse(mine.included.contains(.bar))
    mine.toggle(.bar)
    XCTAssertEqual(mine.state(of: .bar), .neutral)
    XCTAssertTrue(mine.excluded.isEmpty)
  }

  func testTheTwoSetsAreNeverBothHoldingTheSameCuisine() {
    let both = marks([.bar, .japonesa], [.bar])
    XCTAssertTrue(both.included.isDisjoint(with: both.excluded))
    XCTAssertEqual(both.state(of: .bar), .excluded)
  }

  // MARK: - Combination (BR23.4)

  func testNobodyMarkedMeansEverythingNotVetoed() {
    guard case .ready(let filters) = combine(marks(), marks()) else {
      return XCTFail("expected ready")
    }
    XCTAssertNil(filters.includedCuisines)
    XCTAssertEqual(filters.excludedCuisines, [])
  }

  func testOnlyOnePersonMarkedCravingsSoTheirsHold() {
    guard case .ready(let filters) = combine(marks([.bar, .japonesa]), marks()) else {
      return XCTFail("expected ready")
    }
    XCTAssertEqual(filters.includedCuisines, [.bar, .japonesa])
    guard case .ready(let other) = combine(marks(), marks([.italiana])) else {
      return XCTFail("expected ready")
    }
    XCTAssertEqual(other.includedCuisines, [.italiana])
  }

  func testBothMarkedCravingsGivesTheIntersection() {
    guard case .ready(let filters) = combine(marks([.bar, .japonesa]), marks([.japonesa, .italiana]))
    else { return XCTFail("expected ready") }
    XCTAssertEqual(filters.includedCuisines, [.japonesa])
  }

  func testACravingVetoedByTheOtherPersonLeaves() {
    guard case .ready(let filters) = combine(marks([.bar, .japonesa]), marks([], [.bar])) else {
      return XCTFail("expected ready")
    }
    XCTAssertEqual(filters.includedCuisines, [.japonesa])
    XCTAssertEqual(filters.excludedCuisines, [.bar])
  }

  func testVetosAreAdded() {
    guard case .ready(let filters) = combine(marks([], [.bar]), marks([], [.arabe])) else {
      return XCTFail("expected ready")
    }
    XCTAssertNil(filters.includedCuisines)
    XCTAssertEqual(filters.excludedCuisines, [.bar, .arabe])
  }

  func testAnEmptyIntersectionIsNoCommonCravingAndNeverEverything() {
    let result = combine(marks([.bar]), marks([.japonesa]))
    XCTAssertEqual(result, .noCommonCraving(whatToLoosen: .cravingsAndDistance))
  }

  func testAllTheCravingsVetoedIsNoCommonCraving() {
    XCTAssertEqual(
      combine(marks([.bar]), marks([], [.bar])), .noCommonCraving(whatToLoosen: .cravingsAndDistance))
    XCTAssertEqual(
      combine(marks([.bar, .japonesa]), marks([.bar, .japonesa], [.bar, .japonesa])),
      .noCommonCraving(whatToLoosen: .cravingsAndDistance))
  }

  func testWithoutADistanceLimitOnlyTheCravingsAreToLoosen() {
    let unlimited = DrawFilters(source: .myList, distance: .any)
    XCTAssertEqual(
      combine(marks([.bar]), marks([.japonesa]), base: unlimited),
      .noCommonCraving(whatToLoosen: .cravings))
  }

  /// The example of AC5.1.2: the first likes japonesa and italiana, the second likes
  /// italiana and bar, and vetoes japonesa.
  func testTheExampleOfTheStoryComesOutAsItalianaOnly() {
    guard
      case .ready(let filters) = combine(marks([.japonesa, .italiana]), marks([.italiana, .bar], [.japonesa]))
    else { return XCTFail("expected ready") }
    XCTAssertEqual(filters.includedCuisines, [.italiana])
    XCTAssertEqual(filters.excludedCuisines, [.japonesa])
  }

  func testOfTheBaseOnlySourceAndDistanceSurvive() {
    var noisy = DrawFilters(source: .nearby, distance: .km10)
    noisy.includedCuisines = [.bar]
    noisy.excludedCuisines = [.arabe]
    noisy.onlyWantToGo = true

    guard case .ready(let filters) = combine(marks(), marks(), base: noisy) else {
      return XCTFail("expected ready")
    }
    XCTAssertEqual(filters.source, .nearby)
    XCTAssertEqual(filters.distance, .km10)
    XCTAssertNil(filters.includedCuisines)
    XCTAssertEqual(filters.excludedCuisines, [])
    XCTAssertFalse(filters.onlyWantToGo)
  }

  func testAnEmptyIncludedSetNeverBecomesNil() {
    // Every result either carries a non-empty included set or none at all.
    let subsets: [Set<Cuisine>] = [[], [.bar], [.japonesa], [.bar, .japonesa], [.italiana, .bar]]
    for firstIncluded in subsets {
      for secondIncluded in subsets {
        for vetoed in subsets {
          let first = marks(firstIncluded)
          let second = marks(secondIncluded, vetoed)
          let result = combine(first, second)
          if case .ready(let filters) = result, let included = filters.includedCuisines {
            XCTAssertFalse(included.isEmpty)
            XCTAssertTrue(included.isDisjoint(with: filters.excludedCuisines))
          }
          let anyCraving = !first.included.isEmpty || !second.included.isEmpty
          if case .ready(let filters) = result, anyCraving {
            XCTAssertNotNil(filters.includedCuisines, "cravings given: never everything")
          }
        }
      }
    }
  }

  func testCombiningIsFastForAThousandCalls() {
    let first = marks([.bar, .japonesa, .italiana], [.arabe])
    let second = marks([.japonesa, .italiana], [.brunch])
    let clock = ContinuousClock()
    let elapsed = clock.measure {
      for _ in 0..<1_000 { _ = combine(first, second) }
    }
    XCTAssertLessThan(elapsed, .milliseconds(100))
  }

  // MARK: - Fixed texts (BR23.5)

  func testTheTwoTextsAreFixedAndAddTheDistanceOnlyWithALimit() {
    XCTAssertEqual(
      DuoMessages.noCommonCraving(.cravingsAndDistance),
      "Vocês não marcaram nenhuma vontade em comum. Tentem afrouxar as vontades e os vetos ou aumentar a distância.")
    XCTAssertEqual(
      DuoMessages.noCommonCraving(.cravings),
      "Vocês não marcaram nenhuma vontade em comum. Tentem afrouxar as vontades e os vetos.")
    XCTAssertEqual(
      DuoMessages.noPlace(.cravingsAndDistance),
      "Nenhum lugar bate com as escolhas de vocês. Tentem afrouxar as vontades e os vetos ou aumentar a distância.")
    XCTAssertEqual(
      DuoMessages.noPlace(.cravings),
      "Nenhum lugar bate com as escolhas de vocês. Tentem afrouxar as vontades e os vetos.")
  }

  func testWhatToLoosenFollowsTheDistanceLimit() {
    XCTAssertEqual(DuoLoosen(distance: .any), .cravings)
    for limit in [DistanceLimit.km1, .km3, .km10] {
      XCTAssertEqual(DuoLoosen(distance: limit), .cravingsAndDistance)
    }
  }

  func testNoTextNamesACuisineACountOrAPerson() {
    let texts = [DuoLoosen.cravings, .cravingsAndDistance].flatMap {
      [DuoMessages.noCommonCraving($0), DuoMessages.noPlace($0)]
    }
    for text in texts {
      for cuisine in Cuisine.allCases {
        XCTAssertFalse(text.localizedCaseInsensitiveContains(cuisine.displayName), text)
      }
      XCTAssertNil(text.firstMatch(of: /\d/), "no count: \(text)")
      XCTAssertFalse(text.localizedCaseInsensitiveContains("primeira"), text)
      XCTAssertFalse(text.localizedCaseInsensitiveContains("segunda"), text)
    }
  }

  // MARK: - Privacy cover (BR23.7)

  func testTheCoverShowsWheneverTheAppIsNotActive() {
    XCTAssertFalse(DuoPrivacy.isCovered(scenePhase: .active))
    XCTAssertTrue(DuoPrivacy.isCovered(scenePhase: .inactive))
    XCTAssertTrue(DuoPrivacy.isCovered(scenePhase: .background))
  }
}
