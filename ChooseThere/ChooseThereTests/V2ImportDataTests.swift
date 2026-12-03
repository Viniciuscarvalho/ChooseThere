//
//  V2ImportDataTests.swift
//  ChooseThereTests
//
//  The writer, the import service, the sweeper and what an import does to the draw
//  (BR24.7, BR24.9 to BR24.11, NFR2.20, NFR2.21, NFR8.1, NFR8.6, NFR9.36 to NFR9.41, NFR9.48).
//

import class SwiftData.ModelContext
import struct SwiftData.FetchDescriptor
import XCTest

@testable import ChooseThere

/// A counter several actors may touch.
final class Tally: @unchecked Sendable {
  private let lock = NSLock()
  private var items: [String] = []

  func add(_ item: String) {
    lock.withLock { items.append(item) }
  }

  var all: [String] { lock.withLock { items } }
  var count: Int { all.count }
}

extension ImportPlan {
  static func make(_ document: BackupDocument, source: ImportSource = .v2, removed: Int = 0)
    -> ImportPlan
  {
    ImportPlan(
      source: source, placeCount: document.restaurants.count, visitCount: document.visits.count,
      hasPendingBora: document.pendingBora != nil, removedPlaceVisits: removed, document: document)
  }
}

@MainActor
class ImportDataTestCase: XCTestCase {
  var root: URL!
  var store: DataStore!

  override func setUp() async throws {
    try await super.setUp()
    root = FileManager.default.temporaryDirectory
      .appendingPathComponent("\(type(of: self))-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    store = try DataStore(applicationSupport: root)
  }

  override func tearDown() async throws {
    store = nil
    try? FileManager.default.removeItem(at: root)
    try await super.tearDown()
  }

  func places() throws -> [SavedPlace] { try store.read { try $0.places() } }
  func visits() throws -> [PlaceVisit] { try store.read { try $0.visits() } }
  func pending() throws -> PendingBora? { try store.read { try $0.pendingBora() } }

  func seed() throws {
    try store.transaction { context in
      try context.upsert(SavedPlace(id: "old1", name: "Antigo 1", cuisine: .bar, wantToGo: true))
      try context.upsert(SavedPlace(id: "old2", name: "Antigo 2", cuisine: .brasileira))
      try context.insert(BackupFixtures.visit("oldV", placeId: "old1").value)
      try context.replacePendingBora(
        with: PendingBora(id: "oldP", restaurantName: "Antigo", cuisine: .bar, createdAt: .now))
    }
  }

  func snapshot() throws -> String {
    let places = try places().sorted { $0.id < $1.id }
    let visits = try visits().sorted { $0.id < $1.id }
    return "\(places)|\(visits)|\(String(describing: try pending()))"
  }
}

final class V2ImportWriterTests: ImportDataTestCase {
  private func writer(save: (@Sendable (ModelContext) throws -> Void)? = nil) -> ImportStoreWriter {
    if let save { return ImportStoreWriter(container: store.container, save: save) }
    return ImportStoreWriter(container: store.container)
  }

  func testReplaceRemovesEverythingAndWritesTheFileInOneSave() async throws {
    try seed()
    let saves = Tally()
    let writer = writer(save: { saves.add("save"); try $0.save() })

    try await writer.run { context in
      try context.removeAll()
      try context.upsert(place: SavedPlace(id: "n1", name: "Novo", cuisine: .italiana))
      try context.upsert(visit: BackupFixtures.visit("nv", placeId: "n1").value)
      try context.replacePendingBora(with: nil)
    }

    XCTAssertEqual(try places().map(\.id), ["n1"])
    XCTAssertEqual(try visits().map(\.id), ["nv"])
    XCTAssertNil(try pending())
    XCTAssertEqual(saves.count, 1)
  }

  func testAFailureAtAnyPointLeavesTheStoreAsItWas() async throws {
    struct Boom: Error {}
    try seed()
    let before = try snapshot()

    for point in ["beforeFirst", "inTheMiddle", "afterLast", "inTheErase"] {
      do {
        try await writer().run { context in
          if point == "beforeFirst" { throw Boom() }
          if point == "inTheErase" {
            try context.removeAll()
            throw Boom()
          }
          try context.removeAll()
          try context.upsert(place: SavedPlace(id: "n1", name: "Novo 1", cuisine: .italiana))
          if point == "inTheMiddle" { throw Boom() }
          try context.upsert(place: SavedPlace(id: "n2", name: "Novo 2", cuisine: .italiana))
          if point == "afterLast" { throw Boom() }
        }
        XCTFail("\(point) did not fail")
      } catch {
        XCTAssertEqual(error, .writeFailed, point)
      }
      XCTAssertEqual(try snapshot(), before, point)
    }
  }

  func testAFailingSaveRollsEverythingBack() async throws {
    struct DiskFull: Error {}
    try seed()
    let before = try snapshot()
    do {
      try await writer(save: { _ in throw DiskFull() }).run { context in
        try context.removeAll()
        try context.upsert(place: SavedPlace(id: "n1", name: "Novo", cuisine: .bar))
      }
      XCTFail("did not fail")
    } catch {
      XCTAssertEqual(error, .writeFailed)
    }
    XCTAssertEqual(try snapshot(), before)
  }

  func testAConflictBecomesTheTypedError() async throws {
    try seed()
    do {
      try await writer(save: { _ in throw CocoaError(.fileWriteUnknown) }).run { try $0.removeAll() }
      XCTFail("did not fail")
    } catch {
      XCTAssertEqual(error, .writeFailed)
    }
    XCTAssertEqual(try places().count, 2)
  }

  func testUpsertsKeepTheIdsAndTheDatesOfTheFile() async throws {
    let visit = BackupFixtures.visit("v1").value
    try await writer().run { context in
      try context.upsert(visit: visit)
      try context.upsert(
        place: SavedPlace(id: "p1", name: "P", cuisine: .bar, wantToGo: true, archived: true))
    }
    let read = try XCTUnwrap(visits().first)
    XCTAssertEqual(read.id, "v1")
    XCTAssertEqual(read.date, visit.date)
    XCTAssertEqual(read.recordedAt, visit.recordedAt)
    XCTAssertEqual(try places().first?.archived, true)

    // Again: the same id replaces, never duplicates.
    var edited = visit
    edited.rating = 1
    let changed = edited
    try await writer().run { try $0.upsert(visit: changed) }
    XCTAssertEqual(try visits().count, 1)
    XCTAssertEqual(try visits().first?.rating, 1)
    XCTAssertEqual(try visits().first?.recordedAt, visit.recordedAt)
  }

  func testAVisitWithoutAPhotoKeepsTheOneAlreadyStored() async throws {
    var stored = BackupFixtures.visit("v1").value
    stored.photo = Data([9, 9, 9])
    try store.transaction { try $0.insert(stored) }

    var draft = stored
    draft.photo = nil
    draft.rating = 2
    let incoming = draft
    try await writer().run { try $0.upsert(visit: incoming) }

    let read = try XCTUnwrap(store.read { try $0.visit(id: "v1") })
    XCTAssertEqual(read.photo, Data([9, 9, 9]))
    XCTAssertEqual(read.rating, 2)
  }

  func testThePendingBoraIsReplacedOrCleared() async throws {
    try seed()
    let incoming = PendingBora(id: "n", restaurantName: "Novo", cuisine: .bar, createdAt: .now)
    try await writer().run { try $0.replacePendingBora(with: incoming) }
    XCTAssertEqual(try pending()?.id, "n")
    try await writer().run { try $0.replacePendingBora(with: nil) }
    XCTAssertNil(try pending())
  }

  func testAMainActorWriteDuringTheImportEndsConsistent() async throws {
    let writer = writer()
    async let imported: Void = writer.run { context in
      for index in 0..<300 {
        try context.upsert(place: SavedPlace(id: "imp\(index)", name: "I\(index)", cuisine: .bar))
      }
    }
    for index in 0..<20 {
      try store.transaction { try $0.insert(BackupFixtures.visit("main\(index)").value) }
      await Task.yield()
    }
    try await imported

    XCTAssertEqual(try places().count, 300)
    XCTAssertEqual(try visits().count, 20)
  }
}

final class V2BackupImportWriterTests: ImportDataTestCase {
  final class Images: ImageRemoving, @unchecked Sendable {
    let log: Tally
    private let lock = NSLock()
    private var ids: [String] = []

    init(_ log: Tally) { self.log = log }

    var removed: [String] { lock.withLock { ids.sorted() } }

    func remove(restaurantIds: [String]) async {
      log.add("images")
      lock.withLock { ids += restaurantIds }
    }
  }

  @MainActor
  final class Settings: SettingsStoring {
    var current = AppSettings()
    let log: Tally
    init(_ log: Tally) { self.log = log }

    func update(_ change: (inout AppSettings) -> Void) {
      log.add("settings")
      change(&current)
    }
  }

  private let log = Tally()
  private var images: Images!
  private var settings: Settings!

  override func setUp() async throws {
    try await super.setUp()
    images = Images(log)
    settings = Settings(log)
  }

  private func service(failing: Bool = false) -> BackupImportWriter {
    let writer = ImportStoreWriter(
      container: store.container,
      save: { [log] context in
        if failing { throw CocoaError(.fileWriteUnknown) }
        log.add("commit")
        try context.save()
      })
    return BackupImportWriter(writer: writer, settings: settings, images: images)
  }

  private func file(places: [String], visits: [String] = [], pending: Bool = false)
    -> BackupDocument
  {
    var settings = AppSettings()
    settings.city = "Recife"
    settings.repeatLimit = 33
    settings.onboardingDone = true
    return BackupFixtures.document(
      places: places.map { BackupFixtures.place($0) },
      visits: visits.map { BackupFixtures.visit($0, placeId: places.first ?? "a") },
      pending: pending
        ? BackupDocument.Pending(
          PendingBora(id: "fp", restaurantName: "Bora", cuisine: .bar, createdAt: .now)) : nil,
      settings: BackupDocument.Settings(settings))
  }

  func testReplaceWritesTheFileAndReportsTheCounts() async throws {
    try seed()
    let outcome = await service().execute(
      plan: .make(file(places: ["n1", "n2"], visits: ["v1"]), removed: 1), mode: .replace)

    XCTAssertEqual(
      outcome,
      ImportOutcome(kind: .done, placesWritten: 2, visitsWritten: 1, removedPlaceVisits: 1))
    XCTAssertEqual(try places().map(\.id).sorted(), ["n1", "n2"])
    XCTAssertEqual(try visits().map(\.id), ["v1"])
    XCTAssertNil(try pending(), "the file had no pending Bora, so the local one goes")
  }

  /// Fix 2 (BR24.12): the schema 3 sample goes through a real store with "Substituir" and
  /// what is stored is what the file said, with the unknown field ignored.
  func testTheSchema3SampleRoundTripsThroughARealStoreWithReplace() async throws {
    let url = try XCTUnwrap(
      Bundle(for: V2BackupImportWriterTests.self).url(
        forResource: "backup-schema3-sample", withExtension: "json"),
      "the sample file is not in the test bundle")
    let data = try Data(contentsOf: url)
    guard case .success(.current(let document)) = BackupFileCodec.decode(data) else {
      return XCTFail("the sample did not decode as schema 3")
    }
    try seed()

    let outcome = await service().execute(plan: .make(document), mode: .replace)

    XCTAssertEqual(
      outcome, ImportOutcome(kind: .done, placesWritten: 2, visitsWritten: 2, removedPlaceVisits: 0))
    XCTAssertEqual(
      try places().sorted { $0.id < $1.id }, document.restaurants.map(\.saved).sorted { $0.id < $1.id })
    XCTAssertEqual(
      try visits().sorted { $0.id < $1.id }, document.visits.map(\.value).sorted { $0.id < $1.id })
    XCTAssertEqual(try pending()?.id, "bora-1")
    XCTAssertEqual(settings.current.repeatLimit, 21)
    XCTAssertEqual(settings.current.city, "Curitiba")
  }

  /// Fix 3: a "Substituir" writes the document made for it and counts its own removed visits.
  func testReplaceUsesTheReplaceDocumentAndItsOwnRemovedCount() async throws {
    try seed()
    var plan = ImportPlan.make(file(places: ["n1"], visits: ["merge"]), removed: 0)
    plan.replaceDocument = file(places: ["n1"], visits: ["repl"])
    plan.removedPlaceVisitsOnReplace = 1

    let replaced = await service().execute(plan: plan, mode: .replace)
    XCTAssertEqual(replaced.removedPlaceVisits, 1)
    XCTAssertEqual(try visits().map(\.id), ["repl"])
  }

  func testMergeUsesTheMergeDocumentAndCount() async throws {
    var plan = ImportPlan.make(file(places: ["n1"], visits: ["merge"]), removed: 0)
    plan.replaceDocument = file(places: ["n1"], visits: ["repl"])
    plan.removedPlaceVisitsOnReplace = 1

    let merged = await service().execute(plan: plan, mode: .merge)
    XCTAssertEqual(merged.removedPlaceVisits, 0)
    XCTAssertEqual(try visits().map(\.id), ["merge"])
  }

  func testMergeKeepsWhatIsThereAndNeverFalsensWantToGo() async throws {
    try seed()
    let outcome = await service().execute(
      plan: .make(file(places: ["old1", "n1"], visits: ["v1"], pending: true)), mode: .merge)

    XCTAssertEqual(outcome.kind, .done)
    XCTAssertEqual(try places().map(\.id).sorted(), ["n1", "old1", "old2"])
    XCTAssertEqual(try places().first { $0.id == "old1" }?.wantToGo, true)
    XCTAssertEqual(try places().first { $0.id == "old1" }?.name, "Lugar old1")
    XCTAssertEqual(try pending()?.id, "oldP", "the local pending Bora stays")
    XCTAssertEqual(Set(try visits().map(\.id)), ["oldV", "v1"])
  }

  func testMergingTheSameFileTwiceDoesNotDuplicate() async throws {
    try seed()
    let plan = ImportPlan.make(file(places: ["n1"], visits: ["v1"]))
    _ = await service().execute(plan: plan, mode: .merge)
    let once = try snapshot()
    _ = await service().execute(plan: plan, mode: .merge)
    XCTAssertEqual(try snapshot(), once)
  }

  func testAFailedTransactionIsInterruptedAndTouchesNothing() async throws {
    try seed()
    let before = try snapshot()
    let outcome = await service(failing: true).execute(
      plan: .make(file(places: ["n1"])), mode: .replace)

    XCTAssertEqual(outcome, .interrupted)
    XCTAssertEqual(
      outcome.message, "A importação não terminou. Seus dados atuais continuam como estavam.")
    XCTAssertEqual(try snapshot(), before)
    XCTAssertEqual(log.all, [], "no setting and no image before a committed transaction")
    XCTAssertEqual(settings.current, AppSettings())
  }

  func testTheOrderIsTransactionThenSettingsThenImages() async throws {
    try seed()
    _ = await service().execute(plan: .make(file(places: ["n1"])), mode: .replace)
    XCTAssertEqual(log.all, ["commit", "settings", "images"])
  }

  func testReplaceRemovesTheImagesOfPlacesThatLeftAndKeepsTheRest() async throws {
    try seed()
    _ = await service().execute(plan: .make(file(places: ["old2", "n1"])), mode: .replace)
    XCTAssertEqual(images.removed, ["old1"])
  }

  func testMergeNeverRemovesImages() async throws {
    try seed()
    _ = await service().execute(plan: .make(file(places: ["n1"])), mode: .merge)
    XCTAssertEqual(images.removed, [])
    XCTAssertFalse(log.all.contains("images"))
  }

  func testOnlyReplaceAppliesTheSettingsOfTheFileAndNeverTheMarkers() async throws {
    try seed()
    _ = await service().execute(plan: .make(file(places: ["n1"])), mode: .merge)
    XCTAssertEqual(settings.current.city, AppSettings().city, "merge keeps the local settings")

    _ = await service().execute(plan: .make(file(places: ["n1"])), mode: .replace)
    XCTAssertEqual(settings.current.city, "Recife")
    XCTAssertEqual(settings.current.repeatLimit, 33)
    XCTAssertFalse(settings.current.onboardingDone)
  }

  func testInvalidSettingsAreIgnoredAndTheImportGoesOn() async throws {
    var bad = BackupDocument.Settings(AppSettings())
    bad.repeatLimit = 500
    bad.city = ""
    var document = file(places: ["n1"])
    document.settings = bad
    let outcome = await service().execute(plan: .make(document), mode: .replace)
    XCTAssertEqual(outcome.kind, .done)
    XCTAssertEqual(settings.current.repeatLimit, AppSettings().repeatLimit)
  }

  @MainActor
  final class CountingReminder: ReminderScheduling {
    private(set) var calls = 0
    func requestPermissionIfUndetermined() async { calls += 1 }
    func schedule(for pending: PendingBora) { calls += 1 }
    func cancel() { calls += 1 }
  }

  func testImportingDoesNotScheduleOrCancelAReminder() async throws {
    try seed()
    let reminder = CountingReminder()
    let visits = VisitService(store: store, reminder: reminder)
    _ = await service().execute(plan: .make(file(places: ["n1"], pending: true)), mode: .replace)
    _ = try visits.pendingBora()
    XCTAssertEqual(reminder.calls, 0)
    XCTAssertEqual(try places().first { $0.id == "n1" }?.wantToGo, false)
  }
}

final class V2OrphanImageSweeperTests: XCTestCase {
  private var directory: URL!
  private let launched = Date(timeIntervalSince1970: 1_800_000_000)

  override func setUpWithError() throws {
    directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("V2Sweeper-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  }

  override func tearDown() {
    try? FileManager.default.removeItem(at: directory)
  }

  private func image(_ name: String, modified: Date) throws {
    let url = directory.appendingPathComponent(name)
    try Data([1]).write(to: url)
    try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path)
  }

  private var names: Set<String> {
    Set((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [])
  }

  func testItRemovesAnOldImageWithoutAPlaceAndKeepsTheRest() throws {
    let old = launched.addingTimeInterval(-86_400)
    try image("gone.jpg", modified: old)
    try image("kept.jpg", modified: old)
    try image("newer.jpg", modified: launched.addingTimeInterval(60))

    OrphanImageSweeper.sweep(directory: directory, knownIds: ["kept"], launchedAt: launched)

    XCTAssertEqual(names, ["kept.jpg", "newer.jpg"])
  }

  func testItIsIdempotent() throws {
    try image("gone.jpg", modified: launched.addingTimeInterval(-10))
    OrphanImageSweeper.sweep(directory: directory, knownIds: [], launchedAt: launched)
    OrphanImageSweeper.sweep(directory: directory, knownIds: [], launchedAt: launched)
    XCTAssertTrue(names.isEmpty)
  }

  func testAnIdWithASlashUsesTheStoreFilename() throws {
    try image(RestaurantImageStore.filename(forRestaurantId: "a/b"), modified: launched.addingTimeInterval(-10))
    OrphanImageSweeper.sweep(directory: directory, knownIds: ["a/b"], launchedAt: launched)
    XCTAssertEqual(names.count, 1)
  }

  func testAMissingFolderIsNotAnError() {
    OrphanImageSweeper.sweep(
      directory: directory.appendingPathComponent("nao-existe"), knownIds: [], launchedAt: launched)
  }
}

/// The live remover shares the photo folder with the v1 (BR24.1, fix 1).
final class V2LiveImageRemoverTests: XCTestCase {
  func testItDeletesTheFilesOfDepartedPlacesWhenThereIsNoV1Data() async {
    let deleted = Tally()
    let remover = LiveImageRemover(keepsV1Images: { false }, delete: { deleted.add($0) })

    await remover.remove(restaurantIds: ["a", "b/c"])

    XCTAssertEqual(
      deleted.all,
      [
        RestaurantImageStore.filename(forRestaurantId: "a"),
        RestaurantImageStore.filename(forRestaurantId: "b/c"),
      ])
  }

  func testItDeletesNothingWhileTheV1DataIsThere() async {
    let deleted = Tally()
    let remover = LiveImageRemover(keepsV1Images: { true }, delete: { deleted.add($0) })

    await remover.remove(restaurantIds: ["a", "b"])

    XCTAssertEqual(deleted.count, 0)
  }
}

/// What an import does to the draw (BR24.10, NFR8.1, NFR8.6, NFR9.41).
final class V2ImportEffectsTests: ImportDataTestCase {
  private var now = Date(timeIntervalSince1970: 1_800_000_000)

  private func draw(
    _ store: DataStore, repeatLimit: Int = 10, seed: UInt64 = 7
  ) -> (DrawService, VisitService) {
    let settings = FakeSettings()
    settings.current.repeatLimit = repeatLimit
    let visits = VisitService(store: store, now: { [now] in now })
    let service = DrawService(
      places: PlacesService(store: store, settings: settings), visits: visits,
      location: FakeLocation(), settings: settings,
      random: SeededRandomNumberGenerator(seed: seed))
    return (service, visits)
  }

  private func importer(_ target: DataStore) -> BackupImportWriter {
    BackupImportWriter(
      writer: ImportStoreWriter(container: target.container), settings: FakeSettings(),
      images: NoImages())
  }

  private struct NoImages: ImageRemoving {
    func remove(restaurantIds: [String]) async {}
  }

  private func seedPlaces(_ target: DataStore, ids: [String]) throws {
    try target.transaction { context in
      for id in ids { try context.upsert(SavedPlace(id: id, name: "L\(id)", cuisine: .bar)) }
    }
  }

  private func noVisit(_ id: String, placeId: String) -> PlaceVisit {
    var visit = BackupFixtures.visit(id, placeId: placeId).value
    visit.wouldReturn = .no
    return visit
  }

  func testImportedVisitsChangeTheCountLikeSavedOnes() async throws {
    let otherRoot = root.appendingPathComponent("other")
    let other = try DataStore(applicationSupport: otherRoot)
    for target in [store!, other] { try seedPlaces(target, ids: ["a", "b", "c"]) }

    let visit = noVisit("v", placeId: "a")
    try other.transaction { try $0.insert(visit) }
    let document = BackupFixtures.document(places: [], visits: [BackupDocument.Visit(visit)])
    _ = await importer(store).execute(plan: .make(document), mode: .merge)

    let imported = try await draw(store).0.count(DrawFilters())
    let saved = try await draw(other).0.count(DrawFilters())
    XCTAssertEqual(imported, saved)
    XCTAssertEqual(imported.value, 2, "the vetoed place left the draw")
  }

  func testAVetoedPlaceNeverComesOutInAHundredDraws() async throws {
    try seedPlaces(store, ids: ["a", "b", "c"])
    let document = BackupFixtures.document(
      places: [], visits: [BackupDocument.Visit(noVisit("v", placeId: "a"))])
    _ = await importer(store).execute(plan: .make(document), mode: .merge)

    let service = draw(store, seed: 99).0
    for _ in 0..<100 {
      let round = try await service.startRound(DrawFilters())
      XCTAssertNotEqual(round.current.id, "a")
    }
  }

  func testTheSameBackupThroughTheV1AndTheV2PathGivesTheSameCount() async throws {
    let v1: [String: Any] = [
      "schemaVersion": 2, "createdAt": "2026-03-01T10:00:00Z",
      "restaurants": [
        ["id": "a", "name": "A", "category": "bar", "address": "", "city": "SP", "state": "SP",
         "tags": [], "notes": "", "lat": -23.5, "lng": -46.6, "isFavorite": false],
        ["id": "b", "name": "B", "category": "bar", "address": "", "city": "SP", "state": "SP",
         "tags": [], "notes": "", "lat": -23.5, "lng": -46.6, "isFavorite": false],
      ],
      "visits": [
        ["id": UUID().uuidString, "restaurantId": "a", "dateVisited": "2026-02-10T20:00:00Z",
         "rating": 4, "tags": [], "isMatch": true, "wouldReturn": false]
      ],
    ]
    guard case .success(.legacy(let legacy)) = BackupFileCodec.decode(BackupFixtures.json(v1)) else {
      return XCTFail("not the v1 format")
    }
    let converted = LegacyConverter.convert(legacy, localPlaces: [])
    let asV2 = try BackupFileCodec.encode(converted.document)
    guard case .success(.current(let document)) = BackupFileCodec.decode(asV2) else {
      return XCTFail("did not decode as v2")
    }

    let other = try DataStore(applicationSupport: root.appendingPathComponent("other"))
    _ = await importer(store).execute(plan: .make(converted.document, source: .v1), mode: .replace)
    _ = await importer(other).execute(plan: .make(document), mode: .replace)

    let first = try await draw(store).0.count(DrawFilters())
    let second = try await draw(other).0.count(DrawFilters())
    XCTAssertEqual(first, second)
    XCTAssertEqual(first.value, 1)
  }

  func testAVisitOfARemovedPlaceDoesNotWeighAndAPlaceWithThatIdReceivesIt() async throws {
    try seedPlaces(store, ids: ["a", "b"])
    let before = try await draw(store, repeatLimit: 1).0.count(DrawFilters())

    // A "Lugar removido" of a v1 file: no place anywhere and no position.
    var removed = noVisit("gone", placeId: "x")
    removed.restaurantName = LegacyConverter.removedPlaceName
    removed.latitude = nil
    removed.longitude = nil
    removed.cuisine = .outros
    removed.date = BackupFixtures.base.addingTimeInterval(86_400)
    removed.recordedAt = removed.date
    _ = await importer(store).execute(
      plan: .make(BackupFixtures.document(places: [], visits: [BackupDocument.Visit(removed)])),
      mode: .merge)
    let after = try await draw(store, repeatLimit: 1).0.count(DrawFilters())
    XCTAssertEqual(after, before)

    // A place with the same id enters later: the visit now counts and vetoes it.
    _ = await importer(store).execute(
      plan: .make(BackupFixtures.document(places: [BackupFixtures.place("x")])), mode: .merge)
    let later = try await draw(store, repeatLimit: 1).0.count(DrawFilters())
    XCTAssertEqual(later.value, before.value, "x entered and was vetoed at once: still the same count")
  }

  func testAVisitOfARemovedPlaceFromAV2BackupKeepsWeighing() async throws {
    try seedPlaces(store, ids: ["a", "b"])
    // Removed place, but the visit kept its position: the u3 rules apply as before.
    var removed = noVisit("gone", placeId: "x")
    removed.date = BackupFixtures.base.addingTimeInterval(86_400)
    removed.recordedAt = removed.date
    // "a" was visited before, so it holds the only repeat slot until something newer comes.
    var earlier = BackupFixtures.visit("va", placeId: "a").value
    earlier.wouldReturn = .yes
    try store.transaction { try $0.insert(earlier) }
    let before = try await draw(store, repeatLimit: 1).0.count(DrawFilters())
    XCTAssertEqual(before.value, 1)
    _ = await importer(store).execute(
      plan: .make(BackupFixtures.document(places: [], visits: [BackupDocument.Visit(removed)])),
      mode: .merge)
    let after = try await draw(store, repeatLimit: 1).0.count(DrawFilters())
    XCTAssertEqual(after.value, 2, "it takes the only repeat slot, as a saved visit would")
  }

  func testAnImportedBoraOlderThanSevenDaysIsAlreadyExpired() async throws {
    let old = PendingBora(
      id: "p", restaurantName: "Velho", cuisine: .bar,
      createdAt: now.addingTimeInterval(-8 * 86_400))
    _ = await importer(store).execute(
      plan: .make(
        BackupFixtures.document(places: [BackupFixtures.place("a")], pending: BackupDocument.Pending(old))),
      mode: .replace)

    XCTAssertEqual(try pending()?.id, "p", "it is stored")
    let visits = VisitService(store: store, now: { [now] in now })
    XCTAssertNil(try visits.pendingBora(), "and already expired on reading")
  }
}
