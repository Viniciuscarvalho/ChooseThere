//
//  V2VisitsScreenTests.swift
//  ChooseThereTests
//
//  The state behind what the visits change on screen: choosing, result, the visit list,
//  editing and the tap on the reminder (NFR9.11, NFR9.13, NFR9.14).
//

import XCTest

@testable import ChooseThere

@MainActor
final class V2VisitsScreenTests: XCTestCase {
  private let day: TimeInterval = 86_400
  private let start = Date(timeIntervalSince1970: 1_800_000_000)

  // MARK: - Sortear

  /// NFR9.13: the count, the names and the draw use the same places.
  func testCountNamesAndDrawUseTheSameCandidates() async {
    let visits = FakeVisits()
    visits.recorded = [visit("b", wouldReturn: .no)]
    let model = makeSortear([place("a"), place("b"), place("c")], visits: visits, repeatLimit: 0)

    await model.start()
    await model.draw()

    XCTAssertEqual(Set(model.candidates.map(\.id)), ["a", "c"])
    XCTAssertEqual(model.count, 2)
    XCTAssertEqual(model.countLabel, "2 lugares na disputa")
    XCTAssertEqual(Set(model.round?.candidates.map(\.id) ?? []), ["a", "c"])
  }

  func testTheCandidatesFollowTheVisitsAfterAReread() async {
    let visits = FakeVisits()
    let model = makeSortear([place("a"), place("b")], visits: visits, repeatLimit: 1)
    await model.start()
    XCTAssertEqual(model.count, 2)

    visits.recorded = [visit("a")]
    model.reloadVisits()
    XCTAssertEqual(model.candidates.map(\.id), ["b"])
    XCTAssertEqual(model.countLabel, "1 lugar na disputa")

    visits.recorded = [visit("a"), visit("b", wouldReturn: .no)]
    model.reloadVisits()
    XCTAssertEqual(model.countLabel, "1 lugar, incluindo visitados há pouco")
    XCTAssertTrue(model.canDraw)

    visits.recorded = [visit("a", wouldReturn: .no), visit("b", wouldReturn: .no)]
    model.reloadVisits()
    XCTAssertEqual(model.count, 0)
    XCTAssertFalse(model.canDraw)
    XCTAssertEqual(model.emptyState, EmptyState(kind: .onlyWouldNotReturn))
    XCTAssertTrue(model.emptyReason?.contains("não voltaria") == true)
  }

  /// NFR9.11: it never draws without the rules.
  func testAFailedVisitReadStopsTheDrawUntilARetryWorks() async {
    let visits = FakeVisits()
    visits.error = .readFailed
    let model = makeSortear([place("a")], visits: visits)

    await model.start()
    XCTAssertEqual(model.visitsError, "Não deu para ler suas visitas.")
    XCTAssertFalse(model.canDraw)
    await model.draw()
    XCTAssertNil(model.round)

    visits.error = nil
    model.reloadVisits()
    XCTAssertNil(model.visitsError)
    XCTAssertTrue(model.canDraw)
  }

  // MARK: - Result

  func testTheResultWarnsAboutTheLastVisit() {
    let visits = FakeVisits()
    var latest = visit("a")
    latest.tags = [.demorou]
    visits.recorded = [latest]
    let model = makeResult(visits: visits)
    XCTAssertNil(model.warning)

    model.show()

    XCTAssertEqual(model.warning, "Da última vez: demorou")
  }

  // MARK: - Visit list

  func testTheFiltersStartAtTodosAndAnEmptyOneOffersEverything() {
    let visits = FakeVisits()
    visits.recorded = [visit("a", rating: 5), visit("b", rating: 2)]
    let model = VisitsModel(visits: visits)
    model.load()
    XCTAssertEqual(model.filter, .todos)
    XCTAssertEqual(model.filteredItems.map(\.restaurantId), ["a", "b"])
    XCTAssertNil(model.emptyMessage)

    model.filter = .melhores
    XCTAssertEqual(model.filteredItems.map(\.restaurantId), ["a"])

    model.filter = .combinou
    XCTAssertEqual(model.filteredItems, [])
    XCTAssertEqual(model.emptyMessage, "Nenhuma visita neste filtro.")
    XCTAssertTrue(model.offersShowAll)

    model.showAll()
    XCTAssertEqual(model.filter, .todos)
    XCTAssertEqual(model.filteredItems.count, 2)
  }

  func testNoVisitsAndAFailedReadAreToldApart() {
    let visits = FakeVisits()
    let model = VisitsModel(visits: visits)
    model.load()
    XCTAssertEqual(model.emptyMessage, "Registre a primeira depois de um Bora.")
    XCTAssertFalse(model.offersShowAll)

    visits.error = .readFailed
    model.load()
    XCTAssertEqual(model.error, "Não deu para ler suas visitas.")
    XCTAssertNil(model.emptyMessage)
  }

  func testOpeningAVisitLoadsItWithThePhotoOrSaysItCannot() {
    let visits = FakeVisits()
    var saved = visit("a")
    saved.photo = Data([1])
    visits.recorded = [saved]
    let model = VisitsModel(visits: visits)
    model.load()
    XCTAssertNil(model.items.first?.photo)

    XCTAssertEqual(model.open(saved.id)?.photo, Data([1]))

    XCTAssertNil(model.open("gone"))
    XCTAssertEqual(model.error, "Não deu para abrir essa visita.")

    model.load()
    visits.error = .readFailed
    XCTAssertNil(model.open(saved.id), "without the photo the form does not open")
    XCTAssertEqual(model.error, "Não deu para abrir essa visita.")
  }

  // MARK: - Editing

  func testEditingStartsFilledAndOnlyARealChangeCanBeLost() {
    let saved = savedVisit()
    let model = RecordModel(editing: saved, visits: FakeVisits())

    XCTAssertEqual(model.rating, 4)
    XCTAssertEqual(model.date, saved.date)
    XCTAssertEqual(model.wouldReturn, .maybe)
    XCTAssertEqual(model.matched, true)
    XCTAssertEqual(model.tags, [.demorou])
    XCTAssertEqual(model.comment, "bom")
    XCTAssertEqual(model.photo, Data([1]))
    XCTAssertEqual(model.place.name, "Lugar a")
    XCTAssertFalse(model.hasData)

    model.rating = 5
    XCTAssertTrue(model.hasData)
    model.rating = 4
    XCTAssertFalse(model.hasData)
    model.removePhoto()
    XCTAssertTrue(model.hasData)
  }

  func testSavingAnEditChangesThatVisitAndAFailureKeepsWhatWasTyped() {
    let visits = FakeVisits()
    let saved = savedVisit()
    visits.recorded = [saved]
    let model = RecordModel(editing: saved, visits: visits)
    model.rating = 2
    model.comment = "  "
    model.wouldReturn = .no

    visits.writeError = .writeFailed
    XCTAssertFalse(model.save())
    XCTAssertEqual(
      model.error,
      "Não deu para salvar. O que você preencheu continua aqui. Toque em Salvar para tentar de novo."
    )
    XCTAssertEqual(model.rating, 2)
    XCTAssertEqual(model.wouldReturn, .no)

    visits.writeError = nil
    XCTAssertTrue(model.save())

    var expected = saved
    expected.rating = 2
    expected.comment = nil
    expected.wouldReturn = .no
    XCTAssertEqual(visits.updates, [expected])
    XCTAssertEqual(visits.drafts, [], "an edit records no new visit")
  }

  // MARK: - Reminder tap

  /// NFR9.14: only the current pending "Bora" opens its record.
  func testTheTapOpensThePendingRecordOrJustTheList() {
    let visits = FakeVisits()
    let pending = PendingBora(
      id: "p1", restaurantId: "a", restaurantName: "Lugar a", cuisine: .bar, createdAt: start)
    visits.pending = pending
    let model = VisitsModel(visits: visits)

    XCTAssertEqual(model.follow(ReminderDestination(pendingId: "p1")), pending)
    XCTAssertEqual(model.pending, pending, "the list is loaded too")
    XCTAssertNil(model.follow(ReminderDestination(pendingId: "old")))
    XCTAssertNil(model.follow(ReminderDestination(pendingId: nil)))

    visits.error = .readFailed
    XCTAssertNil(model.follow(ReminderDestination(pendingId: "p1")))
    XCTAssertTrue(visits.drafts.isEmpty && visits.boraPlaces.isEmpty, "nothing is created")
  }

  // MARK: - Fixtures

  private func makeSortear(
    _ places: [SavedPlace], visits: FakeVisits, repeatLimit: Int = 10
  ) -> SortearModel {
    let settings = FakeSettings()
    settings.current.repeatLimit = repeatLimit
    let fakePlaces = FakePlaces(places)
    let location = FakeLocation()
    return SortearModel(
      places: fakePlaces,
      draw: DrawService(
        places: fakePlaces, visits: visits, location: location, settings: settings,
        random: SeededRandomNumberGenerator(seed: 3)),
      location: location, settings: settings, visits: visits,
      shuffle: SeededRandomNumberGenerator(seed: 7))
  }

  private func makeResult(visits: FakeVisits) -> ResultModel {
    let winner = place("a")
    let candidate = DrawCandidate(place: winner)
    let location = FakeLocation()
    return ResultModel(
      round: DrawRound(
        filters: DrawFilters(), candidates: [candidate], current: candidate, reason: "",
        shownIds: [winner.id]),
      visits: visits, location: location,
      draw: DrawService(places: FakePlaces([winner]), visits: visits, location: location),
      maps: FakeMaps(opens: true))
  }

  private func place(_ id: String) -> SavedPlace {
    SavedPlace(id: id, name: "Lugar \(id)", cuisine: .bar)
  }

  private func visit(_ placeId: String, rating: Int = 3, wouldReturn: WouldReturn? = nil)
    -> PlaceVisit
  {
    PlaceVisit(
      id: "v-\(placeId)", restaurantId: placeId, restaurantName: "Lugar \(placeId)",
      cuisine: .bar, date: start, recordedAt: start, rating: rating, wouldReturn: wouldReturn)
  }

  private func savedVisit() -> PlaceVisit {
    var saved = visit("a", rating: 4, wouldReturn: .maybe)
    saved.date = start - day
    saved.matched = true
    saved.tags = [.demorou]
    saved.comment = "bom"
    saved.photo = Data([1])
    return saved
  }
}
