//
//  V2ScreenModelTests.swift
//  ChooseThereTests
//
//  The state behind each v2 screen: choosing, result, visits, record and recovery.
//

import SwiftUI
import XCTest

@testable import ChooseThere

@MainActor
final class V2ScreenModelTests: XCTestCase {
  private let here = Coordinate(latitude: -23.55, longitude: -46.63)

  // MARK: - Sortear

  func testACatalogFailureOffersARetryAndKeepsDrawingDisabled() async {
    let places = FakePlaces([place("a", .bar)])
    places.loadError = .readFailed
    let model = makeSortear(places)

    await model.start()
    XCTAssertEqual(model.load, .failed)
    XCTAssertFalse(model.canDraw)

    places.loadError = nil
    await model.start()
    XCTAssertEqual(model.load, .ready)
    XCTAssertTrue(model.canDraw)
  }

  func testMarksChangeTheCountAndNoCandidateIsExplained() async {
    let model = makeSortear(FakePlaces([place("a", .bar), place("b", .japonesa)]))
    await model.start()
    XCTAssertEqual(model.count, 2)
    XCTAssertNil(model.emptyReason)

    model.toggle(.bar)
    XCTAssertEqual(model.count, 1)
    model.toggle(.bar)
    XCTAssertEqual(model.state(of: .bar), .excluded)
    model.toggle(.japonesa)
    model.toggle(.japonesa)

    XCTAssertEqual(model.count, 0)
    XCTAssertFalse(model.canDraw)
    XCTAssertEqual(
      model.emptyState, EmptyState(kind: .zeroResults, loosen: LoosenSuggestion(filter: .excludedCuisine, freed: 2)))
    XCTAssertTrue(model.emptyReason?.contains("2 lugares entram") == true)
  }

  func testTheLastTwoCravingsAreBehindMoreUnlessMarked() async {
    let model = makeSortear(FakePlaces([]))
    XCTAssertEqual(model.visibleCravings.count, 8)
    XCTAssertFalse(model.visibleCravings.contains(.arabe))

    model.showsMore = true
    XCTAssertEqual(model.visibleCravings.count, 10)
    model.toggle(.arabe)
    model.showsMore = false

    XCTAssertEqual(model.visibleCravings.count, 9)
    XCTAssertTrue(model.visibleCravings.contains(.arabe))
  }

  func testPermissionIsAskedOnceAndMissingLocationIsSaidWithoutBlocking() async {
    let location = FakeLocation()
    location.authorization = .denied
    let model = makeSortear(FakePlaces([place("a", .bar)]), location: location)

    await model.start()
    await model.start()

    XCTAssertEqual(location.permissionRequests, 1)
    XCTAssertEqual(model.locationNotice, "Sem localização, sorteamos sem distância.")
    XCTAssertTrue(model.canDraw)
  }

  func testASecondTapDoesNotStartAnotherRound() async {
    let model = makeSortear(FakePlaces([place("a", .bar), place("b", .bar)]))
    await model.start()

    await model.draw()
    let first = model.round
    await model.draw()

    XCTAssertNotNil(first)
    XCTAssertEqual(model.round, first)
    XCTAssertFalse(model.canDraw)
    model.finishRound()
    XCTAssertNil(model.round)
    XCTAssertTrue(model.canDraw)
  }

  func testTheBoardKeepsOneOrderAndOnlyWholeLines() async {
    let all = (0..<20).map { place("p\($0)", $0.isMultiple(of: 2) ? .bar : .japonesa) }
    let model = makeSortear(FakePlaces(all))
    await model.start()
    let order = model.candidates.map(\.id)

    model.toggle(.japonesa)
    model.toggle(.japonesa)

    XCTAssertEqual(model.candidates.map(\.id), order.filter { id in
      all.first { $0.id == id }?.cuisine == .bar
    })
    XCTAssertEqual(BoardLayout.visible(["a", "b", "c", "d"], lines: 4) { $0 == "b" ? 2 : 1 }, ["a", "b", "c"])
    XCTAssertEqual(BoardLayout.visible((1...12).map(String.init), lines: 30) { _ in 1 }.count, 8)
    XCTAssertEqual(BoardLayout.visible(["a", "b", "c", "d"], lines: 1) { _ in 1 }, ["a", "b", "c"])
  }

  // MARK: - Sorteando

  func testTheAnimationShowsRealCandidatesWithTheWinnerAndLastsUnder2Seconds() {
    let all = (0..<20).map { place("p\($0)", .bar) }

    let names = DrawAnimation.names(from: all, winner: all[15])
    let strikes = DrawAnimation.strikeTimes(count: names.count - 1)
    let gaps = zip(strikes.dropFirst(), strikes).map { $0 - $1 }

    XCTAssertEqual(names.count, 8)
    XCTAssertTrue(names.contains(all[15]))
    XCTAssertEqual(names.map(\.id), all.filter(names.contains).map(\.id))
    XCTAssertEqual(strikes.last ?? 0, 1.2, accuracy: 0.001)
    XCTAssertEqual(gaps, gaps.sorted(), "the strikes slow down")
    XCTAssertLessThanOrEqual(DrawAnimation.end, 2)
    XCTAssertEqual(DrawAnimation.strikeTimes(count: 0), [])
  }

  // MARK: - Result

  func testTheReasonDoesNotChangeAfterItIsShown() async {
    let location = FakeLocation()
    location.lastKnownPosition = here
    location.travel = TravelTime(minutes: 7, mode: .driving)
    let visits = FakeVisits()
    visits.recorded = [visit("a", rating: 2)]
    let early = makeResult(location: location, visits: visits)
    let late = makeResult(location: location, visits: visits)

    early.requestTravel()
    await early.travelTask?.value
    early.show()
    late.show()
    late.requestTravel()
    await late.travelTask?.value

    XCTAssertEqual(early.reason, "Fica a 7 minutos")
    XCTAssertEqual(late.reason, "Bate com o que você pediu")
    XCTAssertTrue(late.details.distanceLine?.contains("7 min de carro") == true)
  }

  func testBoraShowsTheRegisteredStateOnlyWhenMapsOpens() async {
    let maps = FakeMaps(opens: false)
    let visits = FakeVisits()
    let model = makeResult(visits: visits, maps: maps)

    await model.bora()
    XCTAssertFalse(model.boraDone)
    XCTAssertNotNil(model.alert)
    XCTAssertEqual(visits.boraPlaces, [])

    maps.opens = true
    model.alert = nil
    await model.bora()
    await model.openAgain()

    XCTAssertTrue(model.boraDone)
    XCTAssertNil(model.alert)
    XCTAssertEqual(visits.boraPlaces.count, 1, "opening the route again records nothing")
    XCTAssertEqual(maps.opened.count, 3)
  }

  /// NFR2.5: with a position and a travel time that never answer, the flow reaches "Bora".
  func testPositionAndTravelThatNeverAnswerDoNotHoldTheFlowToBora() async {
    let location = SilentLocation()
    let places = FakePlaces([place("a", .bar, at: Coordinate(latitude: -23.56, longitude: -46.63))])
    let visits = FakeVisits()
    let draw = DrawService(places: places, visits: visits, location: location)
    let sortear = SortearModel(
      places: places, draw: draw, location: location, settings: FakeSettings(), visits: visits)

    // Opening keeps waiting for the position; nothing else may wait with it.
    let opening = Task { await sortear.start() }
    defer { opening.cancel() }
    let reachedBora = expectation(description: "Bora")
    var result: ResultModel?
    let flow = Task {
      while location.positionRequests == 0 { await Task.yield() }
      await sortear.draw()
      guard let round = sortear.round else { return }
      let model = ResultModel(
        round: round, visits: visits, location: location, draw: draw, maps: FakeMaps(opens: true))
      result = model
      model.requestTravel()
      while location.travelRequests == 0 { await Task.yield() }
      model.show()
      await model.bora()
      reachedBora.fulfill()
    }
    defer {
      flow.cancel()
      result?.leave()
    }

    await fulfillment(of: [reachedBora], timeout: 5)

    XCTAssertEqual(result?.boraDone, true)
    XCTAssertEqual(result?.reason, "Você ainda não foi")
    XCTAssertNil(result?.travel)
    XCTAssertEqual(visits.boraPlaces.map(\.restaurantId), ["a"])
    XCTAssertNil(location.lastKnownPosition)
  }

  // MARK: - Visitas and Registrar

  func testNaoFuiRemovesThePendingAndAFailureKeepsItAndSaysSo() {
    let visits = FakeVisits()
    visits.pending = pending()
    let model = VisitsModel(visits: visits)
    model.load()
    XCTAssertEqual(model.pending, pending())

    visits.error = .writeFailed
    model.notWent()
    XCTAssertNotNil(model.pending)
    XCTAssertNotNil(model.error)

    visits.error = nil
    model.notWent()
    XCTAssertNil(model.pending)
    XCTAssertNil(model.error)
  }

  func testSavingNeedsARatingAndAFailureKeepsWhatWasTyped() {
    let visits = FakeVisits()
    let model = RecordModel(pending: pending(), visits: visits)
    XCTAssertFalse(model.canSave)
    XCTAssertFalse(model.hasData)

    model.comment = "bom"
    XCTAssertTrue(model.hasData)
    XCTAssertFalse(model.save())

    model.rating = 4
    visits.error = .writeFailed
    XCTAssertFalse(model.save())
    XCTAssertEqual(
      model.error,
      "Não deu para salvar. O que você preencheu continua aqui. Toque em Salvar para tentar de novo."
    )
    XCTAssertEqual(model.comment, "bom")

    visits.error = nil
    XCTAssertTrue(model.save())
    XCTAssertEqual(visits.drafts.map(\.rating), [4])
    XCTAssertEqual(visits.drafts.first?.place.restaurantId, "a")
  }

  func testAPhotoThatCannotBeReadIsReportedAndNotAttached() async {
    let model = RecordModel(pending: pending(), visits: FakeVisits())

    await model.loadPhoto { Data("not an image".utf8) }.value

    XCTAssertNil(model.photo)
    XCTAssertNotNil(model.error)
    XCTAssertFalse(model.isLoadingPhoto)
  }

  func testSavingWaitsForThePhotoStillLoading() async {
    let gate = PhotoGate()
    let visits = FakeVisits()
    let model = RecordModel(pending: pending(), visits: visits, reduce: { $0 })
    model.rating = 4

    let loading = model.loadPhoto { await gate.data() }

    XCTAssertTrue(model.isLoadingPhoto)
    XCTAssertFalse(model.canSave)
    XCTAssertEqual(model.saveMessage, "Carregando a foto…")
    XCTAssertFalse(model.save())
    XCTAssertEqual(visits.drafts.count, 0)

    await gate.deliver(Data([1]))
    await loading.value

    XCTAssertNil(model.saveMessage)
    XCTAssertTrue(model.save())
    XCTAssertEqual(visits.drafts.first?.photo, Data([1]))
  }

  func testAPhotoStillLoadingIsSomethingToLose() async {
    let gate = PhotoGate()
    let model = RecordModel(pending: pending(), visits: FakeVisits(), reduce: { $0 })

    let loading = model.loadPhoto { await gate.data() }
    XCTAssertTrue(model.hasData)

    await gate.deliver(Data([1]))
    await loading.value
  }

  func testTheLastPickedPhotoWinsEvenWhenAnEarlierOneArrivesLater() async {
    let slow = PhotoGate()
    let fast = PhotoGate()
    let model = RecordModel(pending: pending(), visits: FakeVisits(), reduce: { $0 })

    let first = model.loadPhoto { await slow.data() }
    let second = model.loadPhoto { await fast.data() }
    await fast.deliver(Data([2]))
    await second.value
    await slow.deliver(Data([1]))
    await first.value

    XCTAssertEqual(model.photo, Data([2]))
    XCTAssertTrue(slow.wasCancelled)
    XCTAssertFalse(model.isLoadingPhoto)
  }

  func testRemovingThePhotoDiscardsTheOneStillLoading() async {
    let gate = PhotoGate()
    let model = RecordModel(pending: pending(), visits: FakeVisits(), reduce: { $0 })
    model.rating = 4

    let loading = model.loadPhoto { await gate.data() }
    model.removePhoto()
    XCTAssertFalse(model.isLoadingPhoto)
    XCTAssertTrue(model.canSave)
    await gate.deliver(Data([1]))
    await loading.value

    XCTAssertNil(model.photo)
    XCTAssertNil(model.error)
    XCTAssertTrue(gate.wasCancelled)
  }

  func testACancelledLoadThatFailsSaysNothing() async {
    let model = RecordModel(pending: pending(), visits: FakeVisits(), reduce: { $0 })

    let loading = model.loadPhoto {
      try await Task.sleep(for: .seconds(3_600))
      return nil
    }
    model.removePhoto()
    await loading.value

    XCTAssertNil(model.error)
  }

  // MARK: - Recovery

  func testRecoveryRetriesOrErasesAndAFailedEraseStaysThere() {
    var broken = true
    var eraseFails = true
    var erased = 0
    let services = makeServices()
    let model = AppModel(
      open: { () throws(DataStoreError) -> AppServices in
        if broken { throw .openFailed }
        return services
      },
      erase: { () throws(DataStoreError) in
        if eraseFails { throw .writeFailed }
        erased += 1
        broken = false
      })

    model.open()
    XCTAssertNil(model.services)
    XCTAssertTrue(model.needsRecovery)

    model.eraseAndRestart()
    XCTAssertTrue(model.needsRecovery)
    XCTAssertNotNil(model.error)

    eraseFails = false
    model.eraseAndRestart()
    XCTAssertEqual(erased, 1)
    XCTAssertNotNil(model.services)
    XCTAssertFalse(model.needsRecovery)
    XCTAssertNil(model.error)
  }

  // MARK: - Tokens

  /// SwiftUI resolves colors on its render thread; a provider tied to the main actor
  /// ends the app there.
  func testTokenColorsResolveOutsideTheMainThread() async {
    let accent = UIColor(Theme.accent)

    let resolved = await Task.detached {
      accent.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
    }.value

    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0
    XCTAssertTrue(resolved.getRed(&red, green: &green, blue: &blue, alpha: nil))
    XCTAssertEqual(red, 0xFF / 255, accuracy: 0.001)
    XCTAssertEqual(green, 0x6A / 255, accuracy: 0.001)
    XCTAssertEqual(blue, 0x33 / 255, accuracy: 0.001)
  }

  // MARK: - Fixtures

  private func makeSortear(_ places: FakePlaces, location: FakeLocation = FakeLocation())
    -> SortearModel
  {
    SortearModel(
      places: places,
      draw: DrawService(places: places, visits: FakeVisits(), location: location),
      location: location,
      settings: FakeSettings(),
      visits: FakeVisits(),
      shuffle: SeededRandomNumberGenerator(seed: 7))
  }

  private func makeResult(
    location: FakeLocation = FakeLocation(),
    visits: FakeVisits = FakeVisits(),
    maps: FakeMaps = FakeMaps(opens: true)
  ) -> ResultModel {
    let winner = place("a", .bar, at: Coordinate(latitude: -23.56, longitude: -46.63))
    let candidate = DrawCandidate(place: winner)
    let round = DrawRound(
      filters: DrawFilters(), candidates: [candidate], current: candidate,
      reason: "Bate com o que você pediu", shownIds: [winner.id])
    return ResultModel(
      round: round, visits: visits, location: location,
      draw: DrawService(places: FakePlaces([winner]), visits: visits, location: location),
      maps: maps)
  }

  private func makeServices() -> AppServices {
    let places = FakePlaces([])
    let visits = FakeVisits()
    let location = FakeLocation()
    return AppServices(
      places: places, editing: places, resolver: FakeResolver(), images: FakeImages(),
      draw: DrawService(places: places, visits: visits, location: location),
      visits: visits, location: location, maps: FakeMaps(opens: true), settings: FakeSettings())
  }

  private func place(_ id: String, _ cuisine: Cuisine, at coordinate: Coordinate? = nil)
    -> SavedPlace
  {
    SavedPlace(
      id: id, name: "Lugar \(id)", cuisine: cuisine, latitude: coordinate?.latitude,
      longitude: coordinate?.longitude)
  }

  private func visit(_ id: String, rating: Int) -> PlaceVisit {
    PlaceVisit(
      id: "v", restaurantId: id, restaurantName: "Lugar \(id)", cuisine: .bar, date: .now,
      recordedAt: .now, rating: rating)
  }

  private func pending() -> PendingBora {
    PendingBora(
      id: "p", restaurantId: "a", restaurantName: "Lugar a", cuisine: .bar,
      createdAt: Date(timeIntervalSince1970: 1_800_000_000))
  }
}

/// Allowed to locate, but neither the position nor the travel time ever arrives. Both
/// give up only when their task is cancelled.
@MainActor
final class SilentLocation: LocationProviding {
  let authorization = LocationAuthorization.authorized
  let lastKnownPosition: Coordinate? = nil
  private(set) var positionRequests = 0
  private(set) var travelRequests = 0

  func requestPermission() {}

  func position() async -> Coordinate? {
    positionRequests += 1
    await silence()
    return nil
  }

  func travelTime(to: Coordinate) async -> TravelTime? {
    travelRequests += 1
    await silence()
    return nil
  }

  private func silence() async {
    while !Task.isCancelled {
      do {
        try await Task.sleep(for: .seconds(3_600))
      } catch {
        return
      }
    }
  }
}

/// A photo read that finishes when the test says so, even after being cancelled.
@MainActor
final class PhotoGate {
  private var waiter: CheckedContinuation<Data?, Never>?
  private(set) var wasCancelled = false

  func data() async -> Data? {
    let data = await withCheckedContinuation { waiter = $0 }
    wasCancelled = Task.isCancelled
    return data
  }

  func deliver(_ data: Data) async {
    while waiter == nil { await Task.yield() }
    waiter?.resume(returning: data)
    waiter = nil
  }
}

@MainActor
final class FakeSettings: SettingsStoring {
  var current = AppSettings()

  func update(_ change: (inout AppSettings) -> Void) {
    change(&current)
  }
}
