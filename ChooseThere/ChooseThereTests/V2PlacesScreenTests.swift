//
//  V2PlacesScreenTests.swift
//  ChooseThereTests
//
//  The models of Lugares, the editor, the detail and Quero ir, the tab bar, and the
//  "Quero ir" action of the result (BR16 to BR22, NFR9.23, NFR9.28, NFR2.17).
//

import XCTest

@testable import ChooseThere

// MARK: - Fakes

actor FakeResolver: PlaceResolving {
  var result: Coordinate?
  var delay: Duration?
  private(set) var calls = 0
  private(set) var lastAddress: String?

  init(result: Coordinate? = nil, delay: Duration? = nil) {
    self.result = result
    self.delay = delay
  }

  func position(address: String?, name: String, city: String) async -> Coordinate? {
    calls += 1
    lastAddress = address
    if let delay { try? await Task.sleep(for: delay) }
    return result
  }
}

/// A picture by place, for screens that change place.
actor ImagesById: ImageProviding {
  private let stored: [String: Data]
  private let generated: [String: Data]
  private(set) var generations: [String] = []

  init(stored: [String: Data] = [:], generated: [String: Data] = [:]) {
    self.stored = stored
    self.generated = generated
  }

  func image(for restaurantId: String) async -> Data? { stored[restaurantId] }

  func generate(for place: PlaceSnapshot) async -> Data? {
    generations.append(place.restaurantId ?? "")
    return generated[place.restaurantId ?? ""]
  }
}

actor FakeImages: ImageProviding {
  var stored: Data?
  var generated: Data?
  private(set) var generations = 0
  private(set) var reads = 0

  init(stored: Data? = nil, generated: Data? = nil) {
    self.stored = stored
    self.generated = generated
  }

  func image(for restaurantId: String) async -> Data? {
    reads += 1
    return stored
  }

  func generate(for place: PlaceSnapshot) async -> Data? {
    generations += 1
    return generated
  }
}

// MARK: - Tests

@MainActor
final class V2PlacesScreenTests: XCTestCase {
  private let here = Coordinate(latitude: -23.5614, longitude: -46.6559)

  private func place(
    _ id: String, _ name: String = "", _ cuisine: Cuisine = .bar, at: Coordinate? = nil,
    wantToGo: Bool = false
  ) -> SavedPlace {
    SavedPlace(
      id: id, name: name.isEmpty ? "Lugar \(id)" : name, cuisine: cuisine,
      address: at == nil ? nil : "Rua \(id)", latitude: at?.latitude, longitude: at?.longitude,
      wantToGo: wantToGo)
  }

  // MARK: - Lugares (BR16.1 to BR16.3)

  func testTheListIsAlphabeticalAndLoadsOnce() {
    let places = FakePlaces([place("2", "Zeta"), place("1", "Alfa"), place("3", "beta")])
    let model = PlacesModel(places: places)

    model.load()

    XCTAssertEqual(model.state, .ready)
    XCTAssertEqual(model.items.map(\.name), ["Alfa", "beta", "Zeta"])
    XCTAssertNil(model.emptyKind)
  }

  func testSearchAndFilterNarrowTheListAndClearBringsItBack() {
    let model = PlacesModel(
      places: FakePlaces([place("1", "Alfa", .bar), place("2", "Beta", .japonesa)]))
    model.load()

    model.query.text = "alf"
    XCTAssertEqual(model.items.map(\.id), ["1"])

    model.query.text = ""
    model.query.cuisine = .japonesa
    XCTAssertEqual(model.items.map(\.id), ["2"])

    model.query.text = "zzz"
    XCTAssertEqual(model.items, [])
    XCTAssertEqual(model.emptyKind, .noMatch)

    model.clearQuery()
    XCTAssertEqual(model.items.count, 2)
    XCTAssertTrue(model.query.isClear)
  }

  func testAnEmptyListInvitesToAddAPlace() {
    let model = PlacesModel(places: FakePlaces([]))
    model.load()

    XCTAssertEqual(model.emptyKind, .noPlaces)
    XCTAssertEqual(model.items, [])
  }

  func testAFailedReadIsNotAnEmptyList() {
    let places = FakePlaces([place("1")])
    places.error = .readFailed
    let model = PlacesModel(places: places)

    model.load()

    XCTAssertEqual(model.state, .failed)
    XCTAssertNotNil(model.error)
    XCTAssertNil(model.emptyKind, "a failure never says the list is empty")
  }

  func testAPlaceWithoutPositionIsMarkedButStaysOnTheList() {
    let model = PlacesModel(
      places: FakePlaces([place("1", at: here), place("2")]))
    model.load()

    XCTAssertFalse(model.lacksPosition(model.items[0]))
    XCTAssertTrue(model.lacksPosition(model.items[1]))
    XCTAssertEqual(model.items.count, 2)
  }

  func testArchivedPlacesDoNotCountAsAList() {
    var archived = place("1")
    archived.archived = true
    let model = PlacesModel(places: FakePlaces([archived]))
    model.load()

    XCTAssertEqual(model.emptyKind, .noPlaces)
  }

  // MARK: - Editor (BR17)

  private func editor(
    _ places: FakePlaces, resolver: FakeResolver = FakeResolver(), editing: SavedPlace? = nil
  ) -> PlaceEditorModel {
    let settings = FakeSettings()
    settings.current.city = "Campinas"
    return PlaceEditorModel(
      places: places, resolver: resolver, settings: settings, editing: editing)
  }

  func testSavingNeedsAName() async {
    let places = FakePlaces([])
    let model = editor(places)

    XCTAssertFalse(model.canSave)
    await model.save()

    XCTAssertEqual(places.places.count, 0)
    XCTAssertNil(model.outcome)
  }

  func testANewPlaceIsSavedWithItsPositionAndTheChosenCity() async {
    let places = FakePlaces([])
    let resolver = FakeResolver(result: here)
    let model = editor(places, resolver: resolver)
    model.draft.name = "Casa do Pão"
    model.draft.address = "Rua A, 1"

    await model.save()

    XCTAssertEqual(places.places.count, 1)
    let saved = places.places[0]
    XCTAssertEqual(saved.name, "Casa do Pão")
    XCTAssertEqual(saved.origin, .manual)
    XCTAssertEqual(saved.city, "Campinas")
    XCTAssertEqual(saved.latitude, here.latitude)
    let calls = await resolver.calls
    XCTAssertEqual(calls, 1)
    guard case .saved(let place, let withoutPosition)? = model.outcome else {
      return XCTFail("expected saved, got \(String(describing: model.outcome))")
    }
    XCTAssertEqual(place.id, saved.id)
    XCTAssertFalse(withoutPosition)
  }

  func testAPositionThatFailsStillSavesAndWarns() async {
    let places = FakePlaces([])
    let model = editor(places, resolver: FakeResolver(result: nil))
    model.draft.name = "Casa"
    model.draft.address = "Rua que não existe"

    await model.save()

    XCTAssertEqual(places.places.count, 1)
    XCTAssertNil(places.places[0].latitude)
    guard case .saved(_, let withoutPosition)? = model.outcome else {
      return XCTFail("expected saved")
    }
    XCTAssertTrue(withoutPosition, "the screen says the position is missing")
  }

  func testASimilarPlaceAsksBeforeSavingAndNothingIsWrittenMeanwhile() async {
    let places = FakePlaces([place("p1", "Casa do Pão", at: here)])
    let model = editor(places, resolver: FakeResolver(result: here))
    model.draft.name = "Casa do Pão Pinheiros"

    await model.save()

    XCTAssertEqual(model.duplicate?.id, "p1")
    XCTAssertEqual(places.places.count, 1, "nothing written without the choice")
    XCTAssertNil(model.outcome)
  }

  func testSavingAnywayWritesTheSecondPlaceWithoutSearchingAgain() async {
    let places = FakePlaces([place("p1", "Casa do Pão", at: here)])
    let resolver = FakeResolver(result: here)
    let model = editor(places, resolver: resolver)
    model.draft.name = "Casa do Pão Pinheiros"
    await model.save()

    await model.saveAnyway()

    XCTAssertEqual(places.places.count, 2)
    XCTAssertNil(model.duplicate)
    let calls = await resolver.calls
    XCTAssertEqual(calls, 1, "the position found is reused")
  }

  func testOpeningTheExistingOneSavesNothing() async {
    let places = FakePlaces([place("p1", "Casa do Pão", at: here)])
    let model = editor(places, resolver: FakeResolver(result: here))
    model.draft.name = "Casa do Pão"
    await model.save()

    model.openExisting()

    XCTAssertEqual(model.existing?.id, "p1")
    XCTAssertEqual(places.places.count, 1)
    XCTAssertNil(model.duplicate)
  }

  func testAFailedWriteKeepsWhatWasTypedAndExplains() async {
    let places = FakePlaces([])
    places.writeError = .writeFailed
    let model = editor(places, resolver: FakeResolver(result: here))
    model.draft.name = "Casa"
    model.draft.phone = "11 4000-1000"
    model.draft.instagram = "@casa"

    await model.save()

    XCTAssertNil(model.outcome, "the editor does not close")
    XCTAssertEqual(
      model.error,
      "Não deu para salvar. O que você preencheu continua aqui. Toque em Salvar para tentar de novo.")
    XCTAssertEqual(model.draft.name, "Casa")
    XCTAssertEqual(model.draft.phone, "11 4000-1000")
    XCTAssertEqual(model.draft.instagram, "@casa")
    XCTAssertFalse(model.isSaving)

    places.writeError = nil
    await model.save()

    XCTAssertEqual(places.places.count, 1, "the retry writes once")
    XCTAssertNil(model.error)
    XCTAssertNotNil(model.outcome)
  }

  func testTwoTapsOnSalvarWriteOnce() async {
    let places = FakePlaces([])
    let resolver = FakeResolver(result: here, delay: .milliseconds(50))
    let model = editor(places, resolver: resolver)
    model.draft.name = "Casa"

    async let first: Void = model.save()
    async let second: Void = model.save()
    _ = await (first, second)

    XCTAssertEqual(places.places.count, 1)
    let calls = await resolver.calls
    XCTAssertEqual(calls, 1)
  }

  func testEditingKeepsTheIdAndSkipsTheSearchWhenTheAddressDidNotChange() async {
    var original = place("p1", "Casa", at: here)
    original.origin = .nearby
    original.wantToGo = true
    let places = FakePlaces([original])
    let resolver = FakeResolver(result: nil)
    let model = editor(places, resolver: resolver, editing: original)
    model.draft.name = "Casa Nova"

    await model.save()

    XCTAssertEqual(places.places.count, 1)
    XCTAssertEqual(places.places[0].id, "p1")
    XCTAssertEqual(places.places[0].name, "Casa Nova")
    XCTAssertEqual(places.places[0].origin, .nearby)
    XCTAssertTrue(places.places[0].wantToGo)
    XCTAssertEqual(places.places[0].latitude, here.latitude)
    let calls = await resolver.calls
    XCTAssertEqual(calls, 0)
  }

  func testEditingNeverWarnsAboutItself() async {
    let original = place("p1", "Casa", at: here)
    let places = FakePlaces([original])
    let model = editor(places, resolver: FakeResolver(result: here), editing: original)
    model.draft.address = "Rua nova, 9"

    await model.save()

    XCTAssertNil(model.duplicate)
    XCTAssertNotNil(model.outcome)
  }

  func testAnInvalidInstagramBlocksSaving() async {
    let places = FakePlaces([])
    let model = editor(places)
    model.draft.name = "Casa"
    model.draft.instagram = "dois nomes"

    XCTAssertFalse(model.canSave)
    XCTAssertEqual(model.issues, [.instagramInvalid])
    await model.save()
    XCTAssertEqual(places.places.count, 0)
  }

  func testAFailedReadOfThePlacesNeverHidesADuplicateAsNone() async {
    let places = FakePlaces([])
    places.error = .readFailed
    let model = editor(places, resolver: FakeResolver(result: here))
    model.draft.name = "Casa"

    await model.save()

    XCTAssertNil(model.outcome, "without the list there is no safe comparison")
    XCTAssertNotNil(model.error)
  }

  // MARK: - Detail (BR20, BR21)

  private func visit(
    _ id: String, of placeId: String, day: Int, tags: Set<VisitTag> = [], rating: Int = 4
  ) -> PlaceVisit {
    let date = Date.now - Double(day) * 86_400
    return PlaceVisit(
      id: id, restaurantId: placeId, restaurantName: "Casa", cuisine: .bar, date: date,
      recordedAt: date, rating: rating, tags: tags)
  }

  private func detail(
    _ place: SavedPlace, places: FakePlaces? = nil, visits: FakeVisits = FakeVisits(),
    images: FakeImages = FakeImages(), maps: FakeMaps = FakeMaps(opens: true)
  ) -> PlaceDetailModel {
    PlaceDetailModel(
      place: place, visits: visits, editing: places ?? FakePlaces([place]), images: images,
      maps: maps)
  }

  func testTheTimelineHasOnlyThisPlacesVisitsNewestFirst() {
    let visits = FakeVisits()
    visits.recorded = [
      visit("old", of: "p1", day: 30), visit("other", of: "p2", day: 5),
      visit("new", of: "p1", day: 2),
    ]
    let model = detail(place("p1"), visits: visits)

    model.load()

    XCTAssertEqual(model.timeline.map(\.id), ["new", "old"])
    XCTAssertNil(model.timelineError)
  }

  func testNoVisitsMeansAnEmptyTimelineWithItsPhraseAndNoWarning() {
    let model = detail(place("p1"))

    model.load()

    XCTAssertEqual(model.timeline, [])
    XCTAssertNil(model.warning)
    XCTAssertEqual(model.emptyTimelineMessage, "Você ainda não registrou visita aqui.")
  }

  func testTheDetailShowsThePhotoOfTheMostRecentVisitOnly() {
    var old = visit("old", of: "p1", day: 30)
    old.photo = Data([1])
    var recent = visit("new", of: "p1", day: 2)
    recent.photo = Data([2])
    let visits = FakeVisits()
    visits.recorded = [old, recent]
    let model = detail(place("p1"), visits: visits)

    model.load()
    XCTAssertNil(model.latestPhoto, "the photo is loaded on demand, not with the timeline")
    model.loadLatestPhoto()

    XCTAssertEqual(model.latestPhoto, Data([2]))
    XCTAssertTrue(model.timeline.allSatisfy { $0.photo == nil }, "the timeline keeps no photos")
  }

  func testNoVisitMeansNoPhoto() {
    let model = detail(place("p1"))

    model.load()
    model.loadLatestPhoto()

    XCTAssertNil(model.latestPhoto)
    XCTAssertNil(model.alert)
  }

  func testAMostRecentVisitWithoutPhotoShowsNoPhoto() {
    var old = visit("old", of: "p1", day: 30)
    old.photo = Data([1])
    let visits = FakeVisits()
    visits.recorded = [old, visit("new", of: "p1", day: 2)]
    let model = detail(place("p1"), visits: visits)

    model.load()
    model.loadLatestPhoto()

    XCTAssertNil(model.latestPhoto, "never an older visit's photo")
  }

  func testAFailedPhotoReadLeavesTheDetailWorking() {
    var recent = visit("new", of: "p1", day: 2)
    recent.photo = Data([2])
    let visits = FakeVisits()
    visits.recorded = [recent]
    let model = detail(place("p1"), visits: visits)
    model.load()
    visits.error = .readFailed

    model.loadLatestPhoto()

    XCTAssertNil(model.latestPhoto)
    XCTAssertNil(model.alert, "a photo that does not load is not an error to show")
    XCTAssertEqual(model.timeline.map(\.id), ["new"])
    XCTAssertNil(model.timelineError)
  }

  func testAFailedReadIsNotAnEmptyTimeline() {
    let visits = FakeVisits()
    visits.error = .readFailed
    let model = detail(place("p1"), visits: visits)

    model.load()

    XCTAssertNil(model.emptyTimelineMessage)
  }

  func testAVisitOfTheTimelineOpensWithItsPhoto() {
    let visits = FakeVisits()
    var recorded = visit("v1", of: "p1", day: 2)
    recorded.photo = Data([1, 2, 3])
    visits.recorded = [recorded]
    let model = detail(place("p1"), visits: visits)
    model.load()

    XCTAssertNil(model.timeline.first?.photo, "the timeline loads no photos")
    let opened = model.openVisit(id: "v1")

    XCTAssertEqual(opened?.photo, Data([1, 2, 3]), "editing needs the photo, or saving erases it")
  }

  func testAVisitThatCannotBeOpenedSaysSo() {
    let visits = FakeVisits()
    visits.recorded = [visit("v1", of: "p1", day: 2)]
    let model = detail(place("p1"), visits: visits)
    model.load()
    visits.error = .readFailed

    XCTAssertNil(model.openVisit(id: "v1"))
    XCTAssertEqual(model.alert, "Não deu para abrir essa visita.")
  }

  func testRegisteringAVisitFromTheDetailTargetsThisPlaceWithoutSavingAPending() {
    let visits = FakeVisits()
    let model = detail(place("p1", "Casa", at: here), visits: visits)

    let target = model.recordTarget()

    XCTAssertEqual(target.restaurantId, "p1")
    XCTAssertEqual(target.restaurantName, "Casa")
    XCTAssertEqual(target.latitude, here.latitude)
    XCTAssertEqual(target.cuisine, .bar)
    XCTAssertEqual(visits.boraPlaces.count, 0, "no Bora is born here (BR20.1)")
    XCTAssertNil(visits.pending)
  }

  func testTheWarningComesFromTheLatestVisitOnly() {
    let visits = FakeVisits()
    visits.recorded = [
      visit("old", of: "p1", day: 30, tags: [.demorou]),
      visit("new", of: "p1", day: 2, tags: [.decepcionante]),
    ]
    let model = detail(place("p1"), visits: visits)

    model.load()

    XCTAssertEqual(model.warning, VisitAssessment.warningLine([.decepcionante]))
    XCTAssertNotNil(model.warning)
  }

  func testAFailedReadOfTheVisitsKeepsThePlaceAndSaysSo() {
    let visits = FakeVisits()
    visits.error = .readFailed
    let model = detail(place("p1", "Casa"), visits: visits)

    model.load()

    XCTAssertEqual(model.place.name, "Casa")
    XCTAssertEqual(model.timelineError, "Não deu para ler as visitas deste lugar.")
    XCTAssertNil(model.warning)
  }

  func testTheRouteOpensMapsAndRegistersNoBora() async {
    let maps = FakeMaps(opens: true)
    let visits = FakeVisits()
    let model = detail(place("p1", at: here), visits: visits, maps: maps)

    XCTAssertTrue(model.canOpenRoute)
    await model.openRoute()

    XCTAssertEqual(maps.opened.count, 1)
    XCTAssertEqual(visits.boraPlaces.count, 0, "no Bora from here (BR20.3)")
    XCTAssertNil(model.alert)
  }

  func testWithoutPositionThereIsNoRoute() async {
    let maps = FakeMaps(opens: true)
    let model = detail(place("p1"), maps: maps)

    XCTAssertFalse(model.canOpenRoute)
    await model.openRoute()

    XCTAssertEqual(maps.opened.count, 0)
  }

  func testMapsThatDoesNotOpenGivesAMessage() async {
    let model = detail(place("p1", at: here), maps: FakeMaps(opens: false))

    await model.openRoute()

    XCTAssertEqual(
      model.alert, "O Mapas não abriu. Confira se o app Mapas está instalado e tente de novo.")
  }

  func testRemovingDeletesThePlaceAndKeepsTheVisits() {
    let places = FakePlaces([place("p1"), place("p2")])
    let visits = FakeVisits()
    visits.recorded = [visit("v", of: "p1", day: 1)]
    let model = detail(place("p1"), places: places, visits: visits)

    let removed = model.remove()

    XCTAssertTrue(removed)
    XCTAssertEqual(places.places.map(\.id), ["p2"])
    XCTAssertEqual(visits.recorded.count, 1)
  }

  func testAFailedRemovalKeepsThePlaceAndExplains() {
    let places = FakePlaces([place("p1")])
    places.writeError = .writeFailed
    let model = detail(place("p1"), places: places)

    let removed = model.remove()

    XCTAssertFalse(removed)
    XCTAssertEqual(places.places.count, 1)
    XCTAssertEqual(model.alert, "Não deu para remover. Tente de novo.")
  }

  func testQueroIrTogglesAndFailsWithoutChangingTheState() {
    let places = FakePlaces([place("p1")])
    let model = detail(place("p1"), places: places)

    model.toggleWantToGo()
    XCTAssertTrue(model.place.wantToGo)
    XCTAssertTrue(places.places[0].wantToGo)

    places.writeError = .writeFailed
    model.toggleWantToGo()
    XCTAssertTrue(model.place.wantToGo, "a failure leaves the state as it was")
    XCTAssertEqual(model.alert, "Não deu para marcar. Tente de novo.")

    places.writeError = nil
    model.toggleWantToGo()
    XCTAssertFalse(model.place.wantToGo)
  }

  func testAStoredImageIsShownWithoutGenerating() async {
    let images = FakeImages(stored: Data([1, 2, 3]), generated: Data([9]))
    let model = detail(place("p1", at: here), images: images)

    await model.loadImage()

    XCTAssertEqual(model.imageData, Data([1, 2, 3]))
    let generations = await images.generations
    XCTAssertEqual(generations, 0)
  }

  func testTheImageIsGeneratedOnlyOncePerOpening() async {
    let images = FakeImages(stored: nil, generated: nil)
    let model = detail(place("p1", at: here), images: images)

    await model.loadImage()
    await model.loadImage()
    await model.loadImage()

    XCTAssertNil(model.imageData, "no image means only the name (BR21.1)")
    let generations = await images.generations
    XCTAssertEqual(generations, 1)
    XCTAssertNil(model.alert)
  }

  func testAGeneratedImageIsShown() async {
    let images = FakeImages(stored: nil, generated: Data([7]))
    let model = detail(place("p1", at: here), images: images)

    await model.loadImage()

    XCTAssertEqual(model.imageData, Data([7]))
  }

  func testWithoutPositionNoImageIsGenerated() async {
    let images = FakeImages(stored: nil, generated: Data([7]))
    let model = detail(place("p1"), images: images)

    await model.loadImage()

    XCTAssertNil(model.imageData)
    let generations = await images.generations
    XCTAssertEqual(generations, 0)
  }

  func testLeavingBeforeTheImageEndsDropsItsAnswer() async {
    let images = FakeImages(stored: nil, generated: Data([7]))
    let model = detail(place("p1", at: here), images: images)

    model.leave()
    await model.loadImage()

    XCTAssertNil(model.imageData)
    let generations = await images.generations
    XCTAssertEqual(generations, 0)
  }

  // MARK: - Quero ir (BR19)

  private func wantToGo(
    _ places: FakePlaces, visits: FakeVisits = FakeVisits()
  ) -> WantToGoModel {
    let settings = FakeSettings()
    settings.current.repeatLimit = 0
    let draw = DrawService(
      places: places, visits: visits, location: FakeLocation(), settings: settings,
      random: SeededRandomNumberGenerator(seed: 5))
    return WantToGoModel(places: places, editing: places, draw: draw)
  }

  func testQueroIrListsTheMarkedOnesAlphabetically() {
    let model = wantToGo(
      FakePlaces([
        place("1", "Zeta", wantToGo: true), place("2", "Alfa"), place("3", "beta", wantToGo: true),
      ]))

    model.load()

    XCTAssertEqual(model.items.map(\.name), ["beta", "Zeta"])
    XCTAssertEqual(model.countLabel, "2 lugares")
    XCTAssertNil(model.emptyMessage)
  }

  func testQueroIrWithNothingMarkedExplainsHowToMark() {
    let model = wantToGo(FakePlaces([place("1")]))

    model.load()

    XCTAssertEqual(model.items, [])
    XCTAssertEqual(model.emptyMessage, "Marque Quero ir num resultado ou num lugar.")
    XCTAssertFalse(model.canDraw)
  }

  func testSortearDaquiDrawsOnlyFromTheMarkedOnes() async {
    let model = wantToGo(
      FakePlaces([
        place("1", wantToGo: true), place("2", wantToGo: true), place("3"), place("4"),
      ]))
    model.load()

    await model.drawFromHere()

    let round = try? XCTUnwrap(model.round)
    XCTAssertNotNil(round)
    XCTAssertTrue(["1", "2"].contains(round?.current.id ?? ""))
    XCTAssertEqual(round?.filters.onlyWantToGo, true)
    XCTAssertNil(model.emptyState)
  }

  func testSortearDaquiWithOnlyPlacesNotToReturnToSaysSo() async {
    let places = FakePlaces([place("1", wantToGo: true), place("2")])
    let visits = FakeVisits()
    visits.recorded = [
      PlaceVisit(
        id: "v", restaurantId: "1", restaurantName: "Lugar 1", cuisine: .bar,
        date: .now - 86_400 * 30, recordedAt: .now - 86_400 * 30, rating: 2, wouldReturn: .no)
    ]
    let model = wantToGo(places, visits: visits)
    model.load()

    await model.drawFromHere()

    XCTAssertNil(model.round)
    XCTAssertEqual(model.emptyState?.kind, .onlyWouldNotReturn)
  }

  func testRemovingTheMarkKeepsThePlaceAndLeavesTheList() {
    let places = FakePlaces([place("1", wantToGo: true)])
    let model = wantToGo(places)
    model.load()

    model.removeMark(model.items[0])

    XCTAssertEqual(model.items, [])
    XCTAssertEqual(places.places.count, 1)
    XCTAssertFalse(places.places[0].wantToGo)
  }

  func testAFailedUnmarkKeepsTheListAndExplains() {
    let places = FakePlaces([place("1", wantToGo: true)])
    let model = wantToGo(places)
    model.load()
    places.writeError = .writeFailed

    model.removeMark(model.items[0])

    XCTAssertEqual(model.items.count, 1)
    XCTAssertEqual(model.error, "Não deu para desmarcar. Tente de novo.")
  }

  func testAFailedReadOfQueroIrIsNotAnEmptyList() {
    let places = FakePlaces([place("1", wantToGo: true)])
    places.error = .readFailed
    let model = wantToGo(places)

    model.load()

    XCTAssertNotNil(model.error)
    XCTAssertNil(model.emptyMessage)
  }

  // MARK: - Tab bar (BR22.1)

  func testTheBarHasFourTabsAndStartsOnSortear() {
    XCTAssertEqual(AppTab.allCases, [.sortear, .lugares, .queroIr, .visitas])
    XCTAssertEqual(AppTab.initial, .sortear)
    XCTAssertEqual(AppTab.allCases.map(\.title), ["Sortear", "Lugares", "Quero ir", "Visitas"])
    XCTAssertEqual(AppTab.reminderDestination, .visitas)
  }

  // MARK: - Sortear sees the new places (BR16, BR19)

  func testSortearPicksUpAddedPlacesAndKeepsTheOrderOfTheKnownOnes() async {
    let places = FakePlaces((1...6).map { place("\($0)") })
    let location = FakeLocation()
    let model = SortearModel(
      places: places,
      draw: DrawService(places: places, visits: FakeVisits(), location: location),
      location: location, settings: FakeSettings(), visits: FakeVisits(),
      shuffle: SeededRandomNumberGenerator(seed: 7))
    await model.start()
    let before = model.candidates.map(\.id)
    XCTAssertEqual(before.count, 6)

    places.places.append(place("7"))
    model.refreshPlaces()

    let after = model.candidates.map(\.id)
    XCTAssertEqual(after.count, 7)
    XCTAssertEqual(Array(after.filter { $0 != "7" }), before, "the known order stays")
  }

  func testSortearDropsARemovedPlace() async {
    let places = FakePlaces((1...3).map { place("\($0)") })
    let location = FakeLocation()
    let model = SortearModel(
      places: places,
      draw: DrawService(places: places, visits: FakeVisits(), location: location),
      location: location, settings: FakeSettings(), visits: FakeVisits(),
      shuffle: SeededRandomNumberGenerator(seed: 7))
    await model.start()

    places.places.removeAll { $0.id == "2" }
    model.refreshPlaces()

    XCTAssertFalse(model.candidates.contains { $0.id == "2" })
    XCTAssertEqual(model.candidates.count, 2)
  }

  // MARK: - Result: Quero ir (BR19.1, BR19.2)

  private func round(of place: SavedPlace) -> DrawRound {
    let candidate = DrawCandidate(place: place)
    return DrawRound(
      filters: DrawFilters(), candidates: [candidate], current: candidate, reason: "",
      shownIds: [candidate.id])
  }

  private func resultModel(
    _ round: DrawRound, places: FakePlaces
  ) -> ResultModel {
    let location = FakeLocation()
    return ResultModel(
      round: round, visits: FakeVisits(), location: location,
      draw: DrawService(places: places, visits: FakeVisits(), location: location),
      maps: FakeMaps(opens: true), places: places, editing: places)
  }

  // MARK: - Result: the picture (BR21.1, fix 12)

  private func resultModel(_ round: DrawRound, images: any ImageProviding) -> ResultModel {
    let location = FakeLocation()
    let places = FakePlaces([])
    return ResultModel(
      round: round, visits: FakeVisits(), location: location,
      draw: DrawService(places: places, visits: FakeVisits(), location: location),
      maps: FakeMaps(opens: true), images: images)
  }

  func testTheResultShowsTheStoredPictureWithoutGenerating() async {
    let listed = place("1", at: here)
    let images = FakeImages(stored: Data([1, 2]), generated: Data([9]))
    let model = resultModel(round(of: listed), images: images)

    await model.loadImage()

    XCTAssertEqual(model.imageData, Data([1, 2]))
    let generations = await images.generations
    XCTAssertEqual(generations, 0)
  }

  func testTheResultMakesTheMissingPictureOnceAndOnlyWithAPosition() async {
    let images = FakeImages(stored: nil, generated: Data([7]))
    let withPosition = resultModel(round(of: place("1", at: here)), images: images)
    await withPosition.loadImage()
    XCTAssertEqual(withPosition.imageData, Data([7]))

    let nothing = FakeImages(stored: nil, generated: nil)
    let again = resultModel(round(of: place("2", at: here)), images: nothing)
    await again.loadImage()
    await again.loadImage()
    XCTAssertNil(again.imageData, "no picture means only the name")
    let tried = await nothing.generations
    XCTAssertEqual(tried, 1)

    let without = FakeImages(stored: nil, generated: Data([7]))
    let noPosition = resultModel(round(of: place("3")), images: without)
    await noPosition.loadImage()
    XCTAssertNil(noPosition.imageData)
    let neverTried = await without.generations
    XCTAssertEqual(neverTried, 0)
  }

  func testAResultOfAppleMapsNotSavedHasNoPicture() async {
    let result = PlaceSnapshot(name: "Do Mapas", latitude: -23.5, longitude: -46.6, cuisine: .bar)
    let candidate = DrawCandidate(id: "maps-1", result: result, source: .nearby, saved: false)
    let round = DrawRound(
      filters: DrawFilters(), candidates: [candidate], current: candidate, reason: "",
      shownIds: ["maps-1"])
    let images = FakeImages(stored: Data([1]), generated: Data([7]))
    let model = resultModel(round, images: images)

    await model.loadImage()

    XCTAssertNil(model.imageData)
    let reads = await images.reads
    XCTAssertEqual(reads, 0)
  }

  func testTheNextPlaceOfTheRoundBringsItsOwnPictureNotTheOldOne() async {
    let first = place("1", at: here)
    let second = place("2", at: here)
    let a = DrawCandidate(place: first)
    let b = DrawCandidate(place: second)
    let round = DrawRound(
      filters: DrawFilters(), candidates: [a, b], current: a, reason: "", shownIds: ["1"])
    let images = ImagesById(stored: ["1": Data([1])], generated: [:])
    let model = resultModel(round, images: images)
    await model.loadImage()
    XCTAssertEqual(model.imageData, Data([1]))

    await model.chooseLeftOut(b)
    XCTAssertNil(model.imageData, "the old picture leaves with the old place")
    await model.loadImage()
    XCTAssertNil(model.imageData)
    let tried = await images.generations
    XCTAssertEqual(tried, ["2"], "one attempt for the new place")
  }

  func testAPictureThatArrivesAfterLeavingIsDropped() async {
    let images = FakeImages(stored: Data([1]))
    let model = resultModel(round(of: place("1", at: here)), images: images)
    model.leave()

    await model.loadImage()

    XCTAssertNil(model.imageData)
  }

  func testQueroIrOnAListPlaceMarksItAndTogglesBack() {
    let listed = place("1", wantToGo: false)
    let places = FakePlaces([listed])
    let model = resultModel(round(of: listed), places: places)
    model.show()
    XCTAssertFalse(model.isWantToGo)

    model.toggleWantToGo()
    XCTAssertTrue(model.isWantToGo)
    XCTAssertTrue(places.places[0].wantToGo)

    model.toggleWantToGo()
    XCTAssertFalse(model.isWantToGo)
    XCTAssertFalse(places.places[0].wantToGo)
  }

  func testQueroIrOnAMarkedPlaceStartsMarked() {
    let listed = place("1", wantToGo: true)
    let model = resultModel(round(of: listed), places: FakePlaces([listed]))

    model.show()

    XCTAssertTrue(model.isWantToGo)
  }

  func testQueroIrOnAnAppleMapsResultSavesAndMarksInOneStep() {
    let result = PlaceSnapshot(
      restaurantId: nil, name: "Novo", latitude: here.latitude, longitude: here.longitude,
      address: "Rua X", cuisine: .bar)
    let candidate = DrawCandidate(id: "maps-1", result: result, source: .nearby, saved: false)
    let drawn = DrawRound(
      filters: DrawFilters(source: .nearby), candidates: [candidate], current: candidate,
      reason: "", shownIds: ["maps-1"])
    let places = FakePlaces([])
    let model = resultModel(drawn, places: places)

    model.toggleWantToGo()

    XCTAssertEqual(places.markedResults.count, 1)
    XCTAssertEqual(places.places.count, 1)
    XCTAssertTrue(places.places[0].wantToGo)
    XCTAssertTrue(model.isWantToGo)
    XCTAssertTrue(model.isSaved, "it is on the list now")
  }

  func testAFailedMarkLeavesTheResultAsItWasAndExplains() {
    let listed = place("1")
    let places = FakePlaces([listed])
    let model = resultModel(round(of: listed), places: places)
    model.show()
    places.writeError = .writeFailed

    model.toggleWantToGo()

    XCTAssertFalse(model.isWantToGo)
    XCTAssertEqual(model.alert, "Não deu para marcar. Tente de novo.")
  }
}
