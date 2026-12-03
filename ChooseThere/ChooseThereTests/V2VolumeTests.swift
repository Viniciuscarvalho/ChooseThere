//
//  V2VolumeTests.swift
//  ChooseThereTests
//
//  500 places and 1,000 visits: counting stays under 100 ms and the visit list does not
//  read photos (NFR2.3, NFR5.2).
//

import XCTest

@testable import ChooseThere

@MainActor
final class V2VolumeTests: XCTestCase {
  private var root: URL!
  private var store: DataStore!

  override func setUp() async throws {
    try await super.setUp()
    root = FileManager.default.temporaryDirectory
      .appendingPathComponent("V2VolumeTests-\(UUID().uuidString)", isDirectory: true)
    store = try DataStore(applicationSupport: root)
  }

  override func tearDown() async throws {
    store = nil
    try? FileManager.default.removeItem(at: root)
    try await super.tearDown()
  }

  func testTheVisitListDoesNotLoadThePhotosThatStayStored() throws {
    let visits = VisitService(store: store)
    _ = try visits.register(
      VisitDraft(
        place: PlaceSnapshot(restaurantId: "a", name: "Casa A", cuisine: .bar), date: .now,
        rating: 4, photo: Data(repeating: 7, count: 300_000)))

    XCTAssertNil(try visits.visits().first?.photo)
    XCTAssertEqual(try store.read { try $0.visits() }.first?.photo?.count, 300_000)
  }

  /// NFR2.7 and NFR5.4. The target is 100 ms; the test fails above 300 ms, to leave room
  /// for the simulator's variation. The measured times are printed.
  func testTheVisitRulesStayFastWithTheTargetVolume() throws {
    let places = (0..<500).map { index in
      SavedPlace(
        id: "p\(index)", name: "Lugar \(index)",
        cuisine: Cuisine.allCases[index % Cuisine.allCases.count],
        tags: ["tag\(index % 20)", "tag\(index % 7)"],
        latitude: -23.55 + Double(index) * 0.0001, longitude: -46.63)
    }
    try store.transaction { context in
      for place in places { try context.upsert(place) }
      for index in 0..<1_000 {
        let place = places[(index * 7) % places.count]
        try context.insert(
          PlaceVisit(
            id: "v\(index)", restaurantId: place.id, restaurantName: place.name,
            cuisine: place.cuisine, tagsOfPlace: place.tags,
            date: Date(timeIntervalSince1970: Double(index) * 3_600),
            recordedAt: Date(timeIntervalSince1970: Double(index)), rating: 1 + index % 5,
            wouldReturn: index % 11 == 0 ? .no : .yes, matched: index % 2 == 0))
      }
    }
    let settings = AppSettings()
    let filters = DrawFilters(excludedCuisines: [.bar])
    let here = Coordinate(latitude: -23.55, longitude: -46.63)
    func assess(_ history: VisitDigest) -> CandidateAssessment {
      VisitAssessment.assess(
        places: places, history: history, settings: settings, filters: filters, position: here)
    }

    // Rereading: from the stored visits to the new count.
    var start = ContinuousClock.now
    let listed = try VisitService(store: store).visits()
    let history = VisitDigest(listed, calendar: .current)
    let reread = assess(history)
    let rereadTime = ContinuousClock.now - start

    // Recalculating what is already read, with every list filter.
    start = ContinuousClock.now
    let recalculated = assess(VisitDigest(listed, calendar: .current))
    let filtered = VisitFilter.allCases.map { $0.apply(to: listed).count }
    let recalculationTime = ContinuousClock.now - start

    // A tap on a craving: only the count.
    start = ContinuousClock.now
    let counted = assess(history)
    let countTime = ContinuousClock.now - start

    XCTAssertEqual(listed.count, 1_000)
    XCTAssertFalse(reread.eligible.isEmpty)
    XCTAssertEqual(recalculated.count, counted.count)
    XCTAssertEqual(filtered.first, 1_000)
    XCTAssertLessThan(rereadTime, .milliseconds(300), "reread took \(rereadTime)")
    XCTAssertLessThan(
      recalculationTime, .milliseconds(300), "recalculation took \(recalculationTime)")
    XCTAssertLessThan(countTime, .milliseconds(300), "count took \(countTime)")
    print(
      "V2Volume: reread \(rereadTime), recalculation \(recalculationTime), count \(countTime)")
  }

  func testCountingAndListingStayFastWithTheTargetVolume() throws {
    let places = (0..<500).map { index in
      SavedPlace(
        id: "p\(index)", name: "Lugar \(index)",
        cuisine: Cuisine.allCases[index % Cuisine.allCases.count],
        latitude: -23.55 + Double(index) * 0.0001, longitude: -46.63)
    }
    try store.transaction { context in
      for place in places { try context.upsert(place) }
      for index in 0..<1_000 {
        try context.insert(
          PlaceVisit(
            id: "v\(index)", restaurantId: "p\(index % 500)", restaurantName: "Lugar",
            cuisine: .bar, date: Date(timeIntervalSince1970: Double(index) * 86_400),
            recordedAt: Date(timeIntervalSince1970: Double(index)), rating: 4))
      }
    }
    let filters = DrawFilters(excludedCuisines: [.bar])
    let here = Coordinate(latitude: -23.55, longitude: -46.63)

    var start = ContinuousClock.now
    let candidates = DrawRules.candidates(from: places, filters: filters, position: here)
    XCTAssertLessThan(ContinuousClock.now - start, .milliseconds(100))
    XCTAssertFalse(candidates.isEmpty)

    start = ContinuousClock.now
    let listed = try VisitService(store: store).visits()
    let elapsed = ContinuousClock.now - start
    XCTAssertEqual(listed.count, 1_000)
    XCTAssertLessThan(elapsed, .seconds(1), "reading the list took \(elapsed)")
    print("V2Volume: 1000 visits read in \(elapsed)")
  }

  /// NFR2.14 and NFR5.9: the Lugares list over 500 places and 1,000 visits, read from the
  /// store, searched and filtered, and one place's timeline, read without the others'.
  /// The target is 100 ms; the test fails above 300 ms. The measured times are printed.
  func testTheLugaresListAndTheTimelineStayFastWithTheTargetVolume() throws {
    var places: [SavedPlace] = []
    for index in 0..<500 {
      let named = (index * 7919) % 500
      var place = SavedPlace(
        id: "p\(index)", name: "Lugar \(named) é",
        cuisine: Cuisine.allCases[index % Cuisine.allCases.count])
      place.neighborhood = "Bairro \(index % 30)"
      place.wantToGo = index % 9 == 0
      if index % 4 != 0 {
        place.latitude = -23.55 + Double(index) * 0.0001
        place.longitude = -46.63
      }
      places.append(place)
    }
    try store.transaction { context in
      for place in places { try context.upsert(place) }
      for index in 0..<1_000 {
        try context.insert(
          PlaceVisit(
            id: "v\(index)", restaurantId: "p\(index % 500)", restaurantName: "Lugar",
            cuisine: .bar, date: Date(timeIntervalSince1970: Double(index) * 86_400),
            recordedAt: Date(timeIntervalSince1970: Double(index)), rating: 4,
            photo: index % 50 == 0 ? Data(repeating: 1, count: 50_000) : nil))
      }
    }
    let settings = FakeSettings()
    let service = PlacesService(store: store, settings: settings)
    let model = PlacesModel(places: service)

    var start = ContinuousClock.now
    model.load()
    let loadTime = ContinuousClock.now - start

    start = ContinuousClock.now
    model.query.text = "lugar 4"
    model.query.cuisine = .bar
    let queryTime = ContinuousClock.now - start

    start = ContinuousClock.now
    let wantToGo = PlacesRules.wantToGo(places)
    let wantToGoTime = ContinuousClock.now - start

    start = ContinuousClock.now
    let timeline = try VisitService(store: store).visits(forRestaurant: "p10")
    let timelineTime = ContinuousClock.now - start

    XCTAssertEqual(model.state, .ready)
    XCTAssertFalse(model.items.isEmpty)
    XCTAssertEqual(wantToGo.count, 56)
    XCTAssertEqual(timeline.count, 2)
    XCTAssertTrue(timeline.allSatisfy { $0.photo == nil })
    XCTAssertLessThan(loadTime, .milliseconds(300), "list load took \(loadTime)")
    XCTAssertLessThan(queryTime, .milliseconds(300), "search took \(queryTime)")
    XCTAssertLessThan(wantToGoTime, .milliseconds(300), "Quero ir took \(wantToGoTime)")
    XCTAssertLessThan(timelineTime, .milliseconds(300), "timeline took \(timelineTime)")
    print(
      "V2Volume places: list \(loadTime), search+filter \(queryTime), Quero ir \(wantToGoTime), timeline \(timelineTime)"
    )
  }

  /// NFR2.10, NFR2.12 and NFR5.6: merging 150 results and suggesting what to loosen with 500
  /// places stay under 100 ms, and a search never starts more than eight queries.
  func testMergingAndLooseningStayFastAndTheQueriesAreCapped() {
    let results = (0..<150).map { index in
      PlaceSnapshot(
        name: "Lugar \(index)", latitude: -23.55 + Double(index) * 0.001, longitude: -46.63,
        cuisine: .outros)
    }
    let batches = [
      NearbyBatch(term: .bar, results: Array(results[0..<75])),
      NearbyBatch(term: .italiana, results: Array(results[50..<150])),
    ]
    var start = ContinuousClock.now
    let merged = NearbyRules.merge(batches)
    let mergeTime = ContinuousClock.now - start
    XCTAssertEqual(merged.count, 150)
    XCTAssertLessThan(mergeTime, .milliseconds(100), "merge took \(mergeTime)")

    let places = (0..<500).map { index in
      SavedPlace(
        id: "p\(index)", name: "Lugar \(index)",
        cuisine: Cuisine.allCases[index % Cuisine.allCases.count],
        latitude: -23.55 + Double(index) * 0.0001, longitude: -46.63)
    }
    var filters = DrawFilters(excludedCuisines: Set(Cuisine.allCases.prefix(5)))
    filters.distance = .km1
    start = ContinuousClock.now
    let suggestion = DrawRules.loosen(
      places: places, filters: filters, position: Coordinate(latitude: -23.55, longitude: -46.63))
    let loosenTime = ContinuousClock.now - start
    XCTAssertNotNil(suggestion)
    XCTAssertLessThan(loosenTime, .milliseconds(100), "loosen took \(loosenTime)")
    print("V2Volume: merge \(mergeTime), loosen \(loosenTime)")

    var many = DrawFilters()
    many.includedCuisines = Set(Cuisine.allCases)
    XCTAssertLessThanOrEqual(NearbyRules.query(for: many).terms.count, 8)
  }
  // MARK: - After an import (u6)

  private struct NoImages: ImageRemoving {
    func remove(restaurantIds: [String]) async {}
  }

  /// NFR5.12 and NFR5.14: the volume that arrives by import is read, drawn and listed as
  /// fast as the one built by hand. The target is 100 ms for the draw; the test fails above
  /// 300 ms. The measured times are printed.
  func testTheImportedReferenceAndLargestVolumesStayWithinTheMeasuredTargets() async throws {
    for (places, visits) in [(500, 1_000), (500, 5_000), (1_000, 20_000)] {
      let document = BackupFixtures.document(
        places: (0..<places).map { BackupFixtures.place("p\($0)") },
        visits: (0..<visits).map { BackupFixtures.visit("v\($0)", placeId: "p\($0 % places)") })
      let writer = BackupImportWriter(
        writer: ImportStoreWriter(container: store.container), settings: FakeSettings(),
        images: NoImages())
      let started = ContinuousClock.now
      let outcome = await writer.execute(plan: .make(document), mode: .replace)
      let importTime = ContinuousClock.now - started
      XCTAssertEqual(outcome.kind, .done)

      let settings = FakeSettings()
      let visitService = VisitService(store: store)
      let draw = DrawService(
        places: PlacesService(store: store, settings: settings), visits: visitService,
        location: FakeLocation(), settings: settings)

      var start = ContinuousClock.now
      let count = try await draw.count(DrawFilters())
      let countTime = ContinuousClock.now - start
      XCTAssertGreaterThan(count.value, 0)

      start = ContinuousClock.now
      let listed = try visitService.visits()
      let listTime = ContinuousClock.now - start
      XCTAssertEqual(listed.count, visits)
      XCTAssertTrue(listed.allSatisfy { $0.photo == nil })

      start = ContinuousClock.now
      _ = try await draw.startRound(DrawFilters())
      let drawTime = ContinuousClock.now - start

      print(
        "V2Volume import \(places)/\(visits): import \(importTime), count \(countTime), list \(listTime), draw \(drawTime)"
      )
      // The 100 ms targets were set for 1,000 visits and the reads grow with the visits
      // (NFR5.12 asks for linear scaling), so the bound grows with them.
      let scale = max(1, Double(visits) / 1_000)
      let bound = Duration.milliseconds(300) * scale
      XCTAssertLessThan(countTime, bound, "count took \(countTime)")
      XCTAssertLessThan(drawTime, bound, "draw took \(drawTime)")
      XCTAssertLessThan(listTime, .seconds(1) * scale, "list took \(listTime)")
      // NFR2.21 and NFR5.12: under 5 s at the reference volume, under 4 times that at the
      // largest. Measured after the index fix (the writer copied it on every insert): about
      // 0.5 s, 2.6 s and 5.3 s; the 20 s ceiling is the spec's, with room for a loaded machine.
      XCTAssertLessThan(
        importTime, visits > 5_000 ? .seconds(20) : .seconds(5), "import took \(importTime)")
    }
  }

  // MARK: - Review prompt count (u7)

  /// NFR5.16 and NFR9.50: the count of high ratings reads no rows into memory.
  func testCountingTheHighRatingsStaysFastWithTwentyThousandVisits() throws {
    try store.transaction { context in
      for index in 0..<20_000 {
        try context.insert(
          PlaceVisit(
            id: "v\(index)", restaurantId: "p", restaurantName: "Lugar", cuisine: .bar,
            date: Date(timeIntervalSince1970: Double(index) * 60),
            recordedAt: Date(timeIntervalSince1970: Double(index)),
            rating: index % 10 < 3 ? 4 + index % 2 : 1 + index % 3))
      }
    }
    let service = VisitService(store: store)
    // The app has read the store by the time a visit is saved, so the first read of a
    // fresh container is not what this measures.
    _ = try service.ratedHighCount(atLeast: 5)

    let start = ContinuousClock.now
    let high = try service.ratedHighCount(atLeast: 4)
    let elapsed = ContinuousClock.now - start

    XCTAssertEqual(high, 6_000)
    XCTAssertLessThan(elapsed, .milliseconds(50), "count took \(elapsed)")
    print("V2Volume: 20000 visits, high-rating count in \(elapsed)")
  }

  func testTheDefaultCountAndTheServiceCountAgree() throws {
    try store.transaction { context in
      for index in 0..<1_000 {
        try context.insert(
          PlaceVisit(
            id: "v\(index)", restaurantId: "p", restaurantName: "Lugar", cuisine: .bar,
            date: Date(timeIntervalSince1970: Double(index) * 60),
            recordedAt: Date(timeIntervalSince1970: Double(index)), rating: 1 + index % 5))
      }
    }
    let service = VisitService(store: store)
    let fallback = ListOnlyVisits(list: try service.visits())

    XCTAssertEqual(try service.ratedHighCount(atLeast: 4), 400)
    XCTAssertEqual(try fallback.ratedHighCount(atLeast: 4), 400)
  }

  /// A double that only implements the methods that existed before u7: it must keep
  /// compiling, and the default count must work over `visits()`.
  private struct ListOnlyVisits: VisitRecording {
    let list: [PlaceVisit]
    func register(_ draft: VisitDraft) throws(DataStoreError) -> PlaceVisit { throw .writeFailed }
    func pendingBora() throws(DataStoreError) -> PendingBora? { nil }
    func setPendingBora(_ place: PlaceSnapshot) throws(DataStoreError) {}
    func discardPendingBora() throws(DataStoreError) {}
    func visits() throws(DataStoreError) -> [PlaceVisit] { list }
    func latest(for place: PlaceSnapshot) throws(DataStoreError) -> PlaceVisit? { nil }
    func visits(forRestaurant id: String) throws(DataStoreError) -> [PlaceVisit] { [] }
    func visit(id: String) throws(DataStoreError) -> PlaceVisit? { nil }
    func update(_ visit: PlaceVisit) throws(DataStoreError) {}
  }
}
