//
//  V2AssessmentTests.swift
//  ChooseThereTests
//
//  What the visits say about each place and which places stay in the draw
//  (BR8.1 to BR8.4, BR8.6, BR8.7, BR10.1).
//

import XCTest

@testable import ChooseThere

@MainActor
final class V2AssessmentTests: XCTestCase {
  private let day: TimeInterval = 86_400
  private let start = Date(timeIntervalSince1970: 1_800_000_000)

  // MARK: - Latest visit

  func testTheLatestVisitDecidesAndOnlyNoExcludes() {
    let places = [place("a"), place("b"), place("c"), place("d"), place("e")]
    let result = assess(
      places,
      [
        visit("a", day: 0, wouldReturn: .no), visit("a", day: 1, wouldReturn: .yes),
        visit("b", day: 0, wouldReturn: .yes), visit("b", day: 1, wouldReturn: .no),
        visit("c", day: 0, wouldReturn: .maybe), visit("d", day: 0),
      ])

    XCTAssertEqual(result.eligible.map(\.id), ["a", "c", "d", "e"])
    XCTAssertEqual(result.assessments["b"]?.excludedByWouldNotReturn, true)
    XCTAssertEqual(result.assessments["b"]?.lastRating, 3)
    XCTAssertNil(result.assessments["e"]?.lastRating)
    XCTAssertFalse(result.recentsReleased)
    XCTAssertFalse(result.onlyWouldNotReturn)
  }

  func testWithinADayTheNewestRecordIsTheLatest() {
    var first = visit("a", day: 1, wouldReturn: .no)
    var second = visit("a", day: 1, wouldReturn: .yes)
    first.recordedAt = start
    second.recordedAt = start + 60

    XCTAssertEqual(assess([place("a")], [second, first]).eligible.map(\.id), ["a"])
  }

  // MARK: - Recents

  func testRecentsAreTheLastDistinctPlacesAndZeroTurnsItOff() {
    let places = [place("a"), place("b"), place("c")]
    let visits = [
      visit("a", day: 0), visit("b", day: 1), visit("c", day: 2), visit("c", day: 3),
    ]

    let two = assess(places, visits, repeatLimit: 2)
    XCTAssertEqual(two.eligible.map(\.id), ["a"], "c twice counts once, so b is recent too")
    XCTAssertEqual(two.assessments["b"]?.isRecent, true)
    XCTAssertEqual(two.count, DrawCount(value: 1, includesRecents: false))
    XCTAssertEqual(assess(places, visits, repeatLimit: 0).eligible.map(\.id), ["a", "b", "c"])
  }

  func testWhenOnlyRecentsEmptyTheListTheyReturnButNeverWouldNotReturn() {
    let places = [place("a"), place("b")]
    let result = assess(
      places, [visit("a", day: 0), visit("b", day: 1, wouldReturn: .no)], repeatLimit: 10)

    XCTAssertEqual(result.eligible.map(\.id), ["a"])
    XCTAssertTrue(result.recentsReleased)
    XCTAssertEqual(result.count, DrawCount(value: 1, includesRecents: true))
    XCTAssertFalse(result.onlyWouldNotReturn)
  }

  func testOnlyWouldNotReturnIsToldApartFromNoMatch() {
    let places = [place("a"), place("b", .bar)]
    let visits = [visit("a", day: 0, wouldReturn: .no)]

    let excluded = assess(places, visits, filters: DrawFilters(excludedCuisines: [.bar]))
    XCTAssertEqual(excluded.eligible, [])
    XCTAssertTrue(excluded.onlyWouldNotReturn)
    XCTAssertFalse(excluded.recentsReleased)
    XCTAssertEqual(excluded.count, DrawCount(value: 0, includesRecents: false))

    let noMatch = assess(places, visits, filters: DrawFilters(includedCuisines: []))
    XCTAssertEqual(noMatch.eligible, [])
    XCTAssertFalse(noMatch.onlyWouldNotReturn)
  }

  func testTheFiltersAndTheArchivedStillApply() {
    var archived = place("c")
    archived.archived = true

    let result = assess(
      [place("a"), place("b", .bar), archived], [], filters: DrawFilters(excludedCuisines: [.bar]))

    XCTAssertEqual(result.eligible.map(\.id), ["a"])
  }

  // MARK: - Weights

  func testWeightsAddTheRatingsFromOldestToNewestWithinLimits() {
    var visits = (0..<7).map { visit("a", day: $0, rating: 5, tagsOfPlace: ["Sushi", " "]) }
    visits.append(visit("a", day: 7, rating: 2, tagsOfPlace: ["sushi"]))
    visits.append(visit("b", day: 0, rating: 1, cuisine: .bar))
    visits.append(visit("c", day: 0, rating: 4, cuisine: .italiana))
    visits.append(visit("d", day: 0, rating: 3, cuisine: .arabe))

    // Newest first, as the list comes: the rule still reads oldest first.
    let weights = VisitAssessment.weights(from: visits.reversed(), calendar: calendar)

    XCTAssertEqual(weights.cuisine[.japonesa], 4.5, "clamped at 5 before the -0.5")
    XCTAssertEqual(weights.cuisine[.bar], -1)
    XCTAssertEqual(weights.cuisine[.italiana], 0.5)
    XCTAssertEqual(weights.cuisine[.arabe] ?? 0, 0)
    XCTAssertEqual(weights.tags, ["sushi": 4.5], "lowercased, blank tags ignored")
  }

  func testLearningAndAHighLastRatingMultiply() {
    var sushi = place("a")
    sushi.tags = ["Sushi", "ramen"]
    let visits = [visit("a", day: 0, rating: 5, tagsOfPlace: ["sushi"])]

    // 1 + 1 (cuisine) + 1 (sushi), doubled by the last rating.
    XCTAssertEqual(assess([sushi], visits).assessments["a"]?.weight, 6)
    // A place never visited shares the cuisine, so it gets 1 + 1, not doubled.
    XCTAssertEqual(assess([place("b")], visits).assessments["b"]?.weight, 2)
    XCTAssertEqual(assess([sushi], visits, learning: false).assessments["a"]?.weight, 1)
  }

  func testTheWeightNeverGoesBelowTheFloor() {
    let visits = (0..<6).map { visit("a", day: $0, rating: 1) }

    let weight = assess([place("a"), place("b")], visits, repeatLimit: 0).assessments["b"]?.weight

    XCTAssertEqual(weight, 0.1)
  }

  // MARK: - Warnings

  func testSlowAndDisappointingInTheLatestVisitBecomeAWarningEvenWithoutLearning() {
    func line(_ tags: Set<VisitTag>) -> String? {
      var latest = visit("a", day: 1)
      latest.tags = tags
      var older = visit("a", day: 0)
      older.tags = [.demorou, .decepcionante]
      let assessment = assess([place("a")], [latest, older], repeatLimit: 0, learning: false)
        .assessments["a"]
      return assessment.flatMap { VisitAssessment.warningLine($0.warnings) }
    }

    XCTAssertEqual(line([.demorou]), "Da última vez: demorou")
    XCTAssertEqual(line([.decepcionante, .comidaIncrivel]), "Da última vez: decepcionante")
    XCTAssertEqual(line([.demorou, .decepcionante]), "Da última vez: demorou e foi decepcionante")
    XCTAssertNil(line([.comidaIncrivel]))
  }

  // MARK: - Visit filters

  func testEachVisitFilterLooksAtEachVisitAndKeepsTheOrder() {
    var best = visit("a", day: 3, rating: 4)
    best.wouldReturn = .maybe
    var back = visit("b", day: 2, rating: 3, wouldReturn: .yes)
    back.matched = false
    var matched = visit("c", day: 1, rating: 5)
    matched.matched = true
    let all = [best, back, matched]

    XCTAssertEqual(VisitFilter.allCases, [.todos, .melhores, .voltaria, .combinou])
    XCTAssertEqual(VisitFilter.todos.apply(to: all), all)
    XCTAssertEqual(VisitFilter.melhores.apply(to: all), [best, matched])
    XCTAssertEqual(VisitFilter.voltaria.apply(to: all), [back])
    XCTAssertEqual(VisitFilter.combinou.apply(to: all), [matched])
  }

  // MARK: - Fixtures

  private var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
  }

  private func assess(
    _ places: [SavedPlace], _ visits: [PlaceVisit], repeatLimit: Int = 0, learning: Bool = true,
    filters: DrawFilters = DrawFilters()
  ) -> CandidateAssessment {
    var settings = AppSettings()
    settings.repeatLimit = repeatLimit
    settings.learningEnabled = learning
    return VisitAssessment.assess(
      places: places, history: VisitDigest(visits, calendar: calendar), settings: settings,
      filters: filters, position: nil)
  }

  private func place(_ id: String, _ cuisine: Cuisine = .japonesa) -> SavedPlace {
    SavedPlace(id: id, name: "Lugar \(id)", cuisine: cuisine)
  }

  // MARK: - Visits of places that are gone (BR24.9 for the v1 only, BR8 for the rest)

  func testOnlyTheRemovedPlaceOfAV1BackupIsDroppedFromTheDigest() {
    var v1 = visit("gone-v1", day: 1, rating: 5)
    v1.restaurantName = LegacyConverter.removedPlaceName
    v1.cuisine = .outros
    let v2 = visit("gone-v2", day: 2, rating: 4)  // a v2 place born without position, now deleted

    let digest = VisitDigest([v1, v2], calendar: calendar, existingPlaceIds: ["here"])

    XCTAssertNil(digest.latestByPlace["gone-v1"], "the v1 'Lugar removido' weighs nothing")
    XCTAssertEqual(digest.latestByPlace["gone-v2"]?.rating, 4, "a v2 visit keeps its BR8 rules")
    XCTAssertEqual(digest.recentPlaceIds, ["gone-v2"])
  }

  func testARemovedPlaceMarkIsDroppedOnlyWhileItHasNoPositionAndNoPlace() {
    var marked = visit("x", day: 1)
    marked.restaurantName = LegacyConverter.removedPlaceName
    var withPosition = marked
    withPosition.latitude = -23.5
    withPosition.longitude = -46.6

    XCTAssertTrue(VisitDigest([marked], calendar: calendar, existingPlaceIds: ["x"]).latestByPlace.keys.contains("x"))
    XCTAssertTrue(VisitDigest([withPosition], calendar: calendar, existingPlaceIds: []).latestByPlace.keys.contains("x"))
    XCTAssertTrue(VisitDigest([marked], calendar: calendar, existingPlaceIds: nil).latestByPlace.keys.contains("x"))
  }

  private func visit(
    _ placeId: String, day offset: Int, rating: Int = 3, wouldReturn: WouldReturn? = nil,
    cuisine: Cuisine = .japonesa, tagsOfPlace: [String] = []
  ) -> PlaceVisit {
    let date = start + Double(offset) * day
    return PlaceVisit(
      id: "\(placeId)-\(offset)-\(rating)", restaurantId: placeId, restaurantName: "Lugar",
      cuisine: cuisine, tagsOfPlace: tagsOfPlace, date: date, recordedAt: date, rating: rating,
      wouldReturn: wouldReturn)
  }
}
