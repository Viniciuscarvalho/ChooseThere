//
//  V2ContinuityModelTests.swift
//  ChooseThereTests
//
//  The settings, the Look Around run, the first opening, the v1 notice and the import
//  flow (BR24.2 to BR24.6, BR24.9, BR24.11, BR24.13, BR24.14, NFR1.31, NFR2.20 to NFR2.23).
//

import XCTest

@testable import ChooseThere

// MARK: - Fakes

@MainActor
final class FakeExporter: BackupExportProducing {
  var result: Result<URL, ExportError> = .success(URL(fileURLWithPath: "/tmp/Escolhe-ai.json"))
  private(set) var exports = 0
  private(set) var discarded: [URL] = []

  func export() throws(ExportError) -> URL {
    exports += 1
    return try result.get()
  }

  func discard(_ url: URL) { discarded.append(url) }
}

@MainActor
final class FakeExecutor: BackupImportExecuting {
  var outcome = ImportOutcome(kind: .done, placesWritten: 2, visitsWritten: 1, removedPlaceVisits: 0)
  private(set) var executions: [(plan: ImportPlan, mode: ImportMode)] = []

  func execute(plan: ImportPlan, mode: ImportMode) async -> ImportOutcome {
    executions.append((plan, mode))
    return outcome
  }
}

final class FakeLoader: BackupLoading, @unchecked Sendable {
  var result: Result<ImportPlan, ImportError>
  private let lock = NSLock()
  private var threads: [Bool] = []

  init(_ result: Result<ImportPlan, ImportError>) { self.result = result }

  var ranOnTheMainThread: [Bool] { lock.withLock { threads } }

  func load(_ url: URL, localPlaces: [SavedPlace]) -> Result<ImportPlan, ImportError> {
    lock.withLock { threads.append(Thread.isMainThread) }
    return result
  }
}

extension ImportPlan {
  static let sample = ImportPlan.make(
    BackupFixtures.document(
      places: [BackupFixtures.place("a"), BackupFixtures.place("b")],
      visits: [BackupFixtures.visit("v", placeId: "a")],
      pending: BackupDocument.Pending(
        PendingBora(id: "p", restaurantName: "Bora", cuisine: .bar, createdAt: .now))),
    source: .v2, removed: 1)
}

// MARK: - Settings

@MainActor
final class V2SettingsModelTests: XCTestCase {
  private let settings = FakeSettings()
  private let exporter = FakeExporter()
  private let executor = FakeExecutor()
  private var importer: ImportModel!
  private var model: SettingsModel!

  override func setUp() async throws {
    try await super.setUp()
    importer = ImportModel(
      loader: FakeLoader(.success(.sample)), places: FakePlaces([]), executing: executor)
    model = SettingsModel(settings: settings, exporter: exporter, importer: importer)
  }

  func testItExposesWhatTheStoreHolds() {
    var fresh = AppSettings()
    fresh.learningEnabled = false
    fresh.repeatLimit = 7
    fresh.city = "Recife"
    settings.current = fresh
    let model = SettingsModel(settings: settings, exporter: exporter, importer: importer)
    XCTAssertEqual([model.learningEnabled, model.repeatLimit == 7], [false, true])
    XCTAssertEqual(model.city, "Recife")
  }

  func testChangingASettingUpdatesTheModelAtOnce() {
    model.setLearning(false)
    XCTAssertFalse(model.learningEnabled)
    XCTAssertFalse(settings.current.learningEnabled)
    model.setRepeatLimit(3)
    XCTAssertEqual(model.repeatLimit, 3)
    model.setCity("Curitiba")
    XCTAssertEqual(model.city, "Curitiba")
    XCTAssertEqual(settings.current.city, "Curitiba")
  }

  func testTheLimitIsKeptBetweenZeroAndFifty() {
    model.setRepeatLimit(-4)
    XCTAssertEqual(model.repeatLimit, 0)
    model.setRepeatLimit(80)
    XCTAssertEqual(model.repeatLimit, 50)
    XCTAssertEqual(settings.current.repeatLimit, 50)
  }

  func testAnImportThatChangedTheSettingsRereadsTheModel() async {
    settings.current.city = "São Paulo"
    await importer.start(url: URL(fileURLWithPath: "/x.json"))
    settings.current.city = "Recife"  // what the import wrote
    settings.current.repeatLimit = 33
    await importer.merge()
    XCTAssertEqual(model.city, "Recife")
    XCTAssertEqual(model.repeatLimit, 33)
  }

  func testChangingTheCityDoesNotRepeatTheFirstOpening() {
    settings.current.onboardingDone = true
    model.setCity("Natal")
    XCTAssertTrue(settings.current.onboardingDone)
    XCTAssertFalse(
      OnboardingModel(settings: settings, location: FakeLocation(), hasV1Data: { false })
        .isShowingFirstRun)
  }

  func testExportShowsThePhotoWarningFirstAndGeneratesOnlyAfterContinue() {
    model.requestExport()
    XCTAssertEqual(model.exportState, .confirmingPhotos)
    XCTAssertEqual(exporter.exports, 0)

    model.confirmExport()
    guard case .ready(let url) = model.exportState else { return XCTFail("no file") }
    XCTAssertEqual(exporter.exports, 1)

    model.finishExport()
    XCTAssertEqual(exporter.discarded, [url])
    XCTAssertEqual(model.exportState, .idle)
  }

  func testCancelingTheWarningGeneratesNothing() {
    model.requestExport()
    model.cancelExport()
    XCTAssertEqual(model.exportState, .idle)
    XCTAssertEqual(exporter.exports, 0)
    model.confirmExport()  // nothing is waiting for it
    XCTAssertEqual(exporter.exports, 0)
  }

  func testAFailedExportShowsTheFixedMessage() {
    exporter.result = .failure(.tooLarge)
    model.requestExport()
    model.confirmExport()
    XCTAssertEqual(model.exportState, .failed(ExportError.tooLarge.message))
    model.dismissExportError()
    XCTAssertEqual(model.exportState, .idle)
  }

  func testBusyIgnoresASecondTap() async {
    model.requestExport()
    XCTAssertTrue(model.isBusy)
    model.requestExport()
    XCTAssertEqual(model.exportState, .confirmingPhotos)
    XCTAssertFalse(model.canStartImport)
    model.cancelExport()
    XCTAssertFalse(model.isBusy)
    XCTAssertTrue(model.canStartImport)

    await importer.start(url: URL(fileURLWithPath: "/x.json"))  // ready: still busy for the menu
    XCTAssertTrue(model.isBusy)
    model.requestExport()
    XCTAssertEqual(model.exportState, .idle)
  }
}

// MARK: - Look Around

actor TrackingImages: ImageProviding {
  private var have: Set<String>
  private let failing: Set<String>
  private(set) var generated: [String] = []
  private(set) var reads: [String] = []
  var onGenerate: (@Sendable (String) async -> Void)?

  init(have: Set<String> = [], failing: Set<String> = []) {
    self.have = have
    self.failing = failing
  }

  func setHook(_ hook: @escaping @Sendable (String) async -> Void) { onGenerate = hook }

  func image(for restaurantId: String) async -> Data? {
    reads.append(restaurantId)
    return have.contains(restaurantId) ? Data([1]) : nil
  }

  func generate(for place: PlaceSnapshot) async -> Data? {
    let id = place.restaurantId ?? ""
    generated.append(id)
    await onGenerate?(id)
    guard !failing.contains(id) else { return nil }
    have.insert(id)
    return Data([1])
  }
}

@MainActor
final class V2LookAroundRunnerTests: XCTestCase {
  private func places(_ count: Int, prefix: String = "p") -> [SavedPlace] {
    (0..<count).map {
      SavedPlace(
        id: "\(prefix)\($0)", name: "L\($0)", cuisine: .bar, latitude: -23.5, longitude: -46.6)
    }
  }

  func testItWorksInBatchesOfTenAndTheCountsAddUp() async {
    let all = places(25)
    let images = TrackingImages(failing: ["p3", "p14"])
    let runner = LookAroundRunner(places: FakePlaces(all), images: images)

    await runner.run()

    XCTAssertEqual(runner.state, .finished(received: 23, failed: 2, total: 25))
    XCTAssertEqual(runner.batchSizes, [10, 10, 5])
  }

  func testWithoutInternetEverythingCountsAsFailed() async {
    let all = places(12)
    let images = TrackingImages(failing: Set(all.map(\.id)))
    let runner = LookAroundRunner(places: FakePlaces(all), images: images)
    await runner.run()
    XCTAssertEqual(runner.state, .finished(received: 0, failed: 12, total: 12))
  }

  func testAPlaceThatAlreadyHasAnImageIsNeverGenerated() async {
    let images = TrackingImages(have: ["p0", "p1"])
    let runner = LookAroundRunner(places: FakePlaces(places(4)), images: images)
    await runner.run()
    let generated = await images.generated
    XCTAssertEqual(Set(generated), ["p2", "p3"])
    XCTAssertEqual(runner.state, .finished(received: 2, failed: 0, total: 2))
  }

  func testCancelingStopsBetweenBatchesAndShowsTheFinishedOnes() async {
    let images = TrackingImages()
    let runner = LookAroundRunner(places: FakePlaces(places(25)), images: images)
    await images.setHook { id in
      if id == "p0" { await MainActor.run { runner.cancel() } }
    }

    await runner.run()

    XCTAssertEqual(runner.state, .cancelled(received: 10, failed: 0, total: 25))
    let generated = await images.generated
    XCTAssertEqual(generated.count, 10)
  }

  func testTappingAgainRunsOnlyWhatIsStillWithoutAnImage() async {
    let images = TrackingImages(failing: ["p4"])
    let runner = LookAroundRunner(places: FakePlaces(places(6)), images: images)
    await runner.run()
    XCTAssertEqual(runner.state, .finished(received: 5, failed: 1, total: 6))

    await runner.run()
    let generated = await images.generated
    XCTAssertEqual(generated.filter { $0 == "p4" }.count, 2)
    XCTAssertEqual(generated.count, 7, "the five that worked were not asked again")
    XCTAssertEqual(runner.state, .finished(received: 0, failed: 1, total: 1))
  }

  func testNothingToDoFinishesAtOnceWithAMessage() async {
    let runner = LookAroundRunner(
      places: FakePlaces(places(2)), images: TrackingImages(have: ["p0", "p1"]))
    await runner.run()
    XCTAssertEqual(runner.state, .finished(received: 0, failed: 0, total: 0))
    XCTAssertFalse(runner.message?.isEmpty ?? true)
  }

  func testItNeverChangesThePlacesOrTheVisits() async throws {
    let all = places(12)
    let fake = FakePlaces(all)
    let runner = LookAroundRunner(places: fake, images: TrackingImages())
    await runner.run()
    XCTAssertEqual(try fake.all(), all)
    XCTAssertEqual(fake.loads, 0)
  }

  func testAReadFailureEndsWithoutRunning() async {
    let fake = FakePlaces(places(3))
    fake.error = .readFailed
    let runner = LookAroundRunner(places: fake, images: TrackingImages())
    await runner.run()
    XCTAssertEqual(runner.state, .finished(received: 0, failed: 0, total: 0))
    XCTAssertNotNil(runner.message)
  }

  func testTheProgressLineSaysNOfM() async {
    let images = TrackingImages()
    let runner = LookAroundRunner(places: FakePlaces(places(15)), images: images)
    await images.setHook { id in
      if id == "p10" {
        let line = await MainActor.run { runner.progressLine }
        XCTAssertEqual(line, "10 de 15")
      }
    }
    await runner.run()
  }
}

// MARK: - Onboarding and the v1 notice

@MainActor
final class V2OnboardingModelTests: XCTestCase {
  private let settings = FakeSettings()
  private let location = FakeLocation()

  private func model(v1: Bool = false) -> OnboardingModel {
    OnboardingModel(settings: settings, location: location, hasV1Data: { v1 })
  }

  func testCityThenLocationOnePerScreen() {
    let model = model()
    XCTAssertEqual(model.step, .city)
    model.selectedCity = "Recife"
    model.confirmCity()
    XCTAssertEqual(model.step, .location)
    XCTAssertEqual(settings.current.city, "Recife")
    XCTAssertEqual(location.permissionRequests, 0, "the city screen never asks for the permission")
    XCTAssertFalse(settings.current.onboardingDone)
  }

  func testAllowIsTheOnlyOneThatAsksTheSystem() {
    let model = model()
    model.confirmCity()
    model.allowLocation()
    XCTAssertEqual(location.permissionRequests, 1)
    XCTAssertTrue(settings.current.onboardingDone)
    XCTAssertFalse(model.isShowingFirstRun)
  }

  func testNotNowGoesOnWithoutThePermission() {
    let model = model()
    model.confirmCity()
    model.skipLocation()
    XCTAssertEqual(location.permissionRequests, 0)
    XCTAssertTrue(settings.current.onboardingDone)
    XCTAssertFalse(model.isShowingFirstRun)
  }

  func testTheCityDefaultsToTheStoredOneOrSaoPaulo() {
    XCTAssertEqual(model().selectedCity, "São Paulo")
    settings.current.city = "Natal"
    XCTAssertEqual(model().selectedCity, "Natal")
    settings.current.city = "Cidade que não existe"
    XCTAssertEqual(model().selectedCity, "São Paulo")
  }

  @MainActor
  final class Refusing: SettingsStoring {
    var current = AppSettings()
    func update(_ change: (inout AppSettings) -> Void) {}  // the write is lost
  }

  func testAFailureToSaveDoesNotBlockTheApp() {
    let refusing = Refusing()
    let model = OnboardingModel(settings: refusing, location: location, hasV1Data: { false })
    model.confirmCity()
    model.skipLocation()
    XCTAssertFalse(refusing.current.onboardingDone)
    XCTAssertFalse(model.isShowingFirstRun, "the person is not stuck on the first screen")
  }

  func testAnAlreadyDoneFirstOpeningNeverReturns() {
    settings.current.onboardingDone = true
    let model = model()
    XCTAssertFalse(model.isShowingFirstRun)
    XCTAssertEqual(model.step, .done)
  }

  func testTheNoticeShowsOnlyAfterTheFirstOpeningAndWithV1Data() {
    let withData = model(v1: true)
    XCTAssertFalse(withData.showsV1Notice, "the first opening comes first")
    settings.current.onboardingDone = true
    XCTAssertTrue(withData.showsV1Notice)
    XCTAssertFalse(model(v1: false).showsV1Notice)
  }

  func testAnyWayOutOfTheNoticeSavesItAndItNeverComesBack() {
    settings.current.onboardingDone = true
    let model = model(v1: true)
    XCTAssertTrue(model.showsV1Notice)
    model.noticeClosed()
    XCTAssertTrue(settings.current.v1NoticeSeen)
    XCTAssertFalse(model.showsV1Notice)
    XCTAssertFalse(self.model(v1: true).showsV1Notice, "not on the next launch either")
    model.noticeClosed()  // closing the sheet after a button is harmless
    XCTAssertTrue(settings.current.v1NoticeSeen)
  }

  func testTheNoticeIsLookedForOnlyOnce() {
    settings.current.onboardingDone = true
    var asked = 0
    let model = OnboardingModel(
      settings: settings, location: location, hasV1Data: { asked += 1; return true })
    _ = model.showsV1Notice
    _ = model.showsV1Notice
    XCTAssertEqual(asked, 1)
  }
}

// MARK: - Import flow

@MainActor
final class V2ImportModelTests: XCTestCase {
  private let executor = FakeExecutor()
  private let url = URL(fileURLWithPath: "/tmp/backup.json")

  private func model(_ result: Result<ImportPlan, ImportError> = .success(.sample))
    -> (ImportModel, FakeLoader)
  {
    let loader = FakeLoader(result)
    return (ImportModel(loader: loader, places: FakePlaces([]), executing: executor), loader)
  }

  func testItIsValidatingBeforeAnyWaitAndLoadsOffTheMainThread() async {
    let (model, loader) = model()
    let task = Task { await model.start(url: url) }
    await Task.yield()
    XCTAssertEqual(model.state, .validating)
    XCTAssertTrue(model.isBusy)
    await task.value
    XCTAssertEqual(model.state, .ready(.sample))
    XCTAssertEqual(loader.ranOnTheMainThread, [false])
  }

  /// Fix 4: a failed read of the local places is not hidden behind an empty list.
  func testAFailedReadOfTheLocalPlacesStopsTheImportAndSaysSo() async {
    let loader = FakeLoader(.success(.sample))
    let places = FakePlaces([])
    places.error = .readFailed
    let model = ImportModel(loader: loader, places: places, executing: executor)

    await model.start(url: url)

    XCTAssertEqual(model.state, .failed(.localDataUnreadable))
    XCTAssertEqual(model.message, ImportError.localDataUnreadable.message)
    XCTAssertFalse(model.symbol.isEmpty)
    XCTAssertEqual(loader.ranOnTheMainThread, [], "nothing was loaded")
    XCTAssertEqual(executor.executions.count, 0)
    XCTAssertFalse(model.isBusy)
  }

  func testARefusedFileWritesNothingAndShowsTheRightSentence() async {
    for (error, expected) in [
      (ImportError.invalidFile, ImportError.invalidFile.message),
      (.unsupportedVersion, ImportError.unsupportedVersion.message),
      (.tooLarge, ImportError.tooLarge.message),
    ] {
      let (model, _) = model(.failure(error))
      await model.start(url: url)
      XCTAssertEqual(model.state, .failed(error))
      XCTAssertEqual(model.message, expected)
      XCTAssertFalse(model.symbol.isEmpty)
      XCTAssertFalse(model.isBusy)
    }
    XCTAssertEqual(executor.executions.count, 0)
  }

  func testAValidFileShowsTheCountsAndThePendingBora() async {
    let (model, _) = model()
    await model.start(url: url)
    guard case .ready(let plan) = model.state else { return XCTFail("not ready") }
    XCTAssertEqual([plan.placeCount, plan.visitCount], [2, 1])
    XCTAssertTrue(plan.hasPendingBora)
    XCTAssertTrue(model.summary.contains("2 lugares"))
    XCTAssertTrue(model.summary.contains("1 visita"))
  }

  func testReplaceAsksFirstAndRunsOnlyAfterTheSystemConfirmation() async {
    let (model, _) = model()
    await model.start(url: url)
    model.chooseReplace()
    XCTAssertEqual(model.state, .confirmingReplace(.sample))
    XCTAssertEqual(executor.executions.count, 0)

    await model.confirmReplace()
    XCTAssertEqual(executor.executions.map(\.mode), [.replace])
    XCTAssertEqual(model.state, .done(executor.outcome))
  }

  func testWithoutConfirmationItGoesBackToReady() async {
    let (model, _) = model()
    await model.start(url: url)
    model.chooseReplace()
    model.cancelReplace()
    XCTAssertEqual(model.state, .ready(.sample))
    await model.confirmReplace()  // nothing is waiting for it
    XCTAssertEqual(executor.executions.count, 0)
  }

  func testMergeRunsAtOnce() async {
    let (model, _) = model()
    await model.start(url: url)
    await model.merge()
    XCTAssertEqual(executor.executions.map(\.mode), [.merge])
  }

  func testCancelWritesNothing() async {
    let (model, _) = model()
    await model.start(url: url)
    model.cancel()
    XCTAssertEqual(model.state, .idle)
    XCTAssertEqual(executor.executions.count, 0)
    await model.merge()
    XCTAssertEqual(executor.executions.count, 0)
  }

  func testAnInterruptionKeepsThePlanAndTryAgainRepeatsTheChoice() async {
    let (model, _) = model()
    executor.outcome = .interrupted
    await model.start(url: url)
    await model.merge()
    XCTAssertEqual(model.state, .interrupted(.sample, .merge))
    XCTAssertEqual(
      model.message, "A importação não terminou. Seus dados atuais continuam como estavam.")

    executor.outcome = ImportOutcome(kind: .done, placesWritten: 2, visitsWritten: 1, removedPlaceVisits: 1)
    await model.retry()
    XCTAssertEqual(executor.executions.map(\.mode), [.merge, .merge])
    XCTAssertEqual(executor.executions.map(\.plan), [.sample, .sample])
    XCTAssertEqual(model.state, .done(executor.outcome))
  }

  func testDoneShowsTheCountsAndTheRemovedPlaceVisits() async {
    let (model, _) = model()
    executor.outcome = ImportOutcome(kind: .done, placesWritten: 5, visitsWritten: 8, removedPlaceVisits: 3)
    await model.start(url: url)
    await model.merge()
    XCTAssertEqual(model.message, "Pronto: 5 lugares e 8 visitas.")
    XCTAssertTrue(model.detail?.contains("3") ?? false)
    XCTAssertEqual(model.symbol, "checkmark.circle")
  }

  func testEveryStateHasATextAndASymbol() async {
    let (model, _) = model()
    XCTAssertFalse(model.symbol.isEmpty)
    await model.start(url: url)
    model.chooseReplace()
    XCTAssertFalse(model.message.isEmpty)
    XCTAssertFalse(model.symbol.isEmpty)
  }

  func testTheCallbackRunsAfterAnImportThatWrote() async {
    let (model, _) = model()
    var calls = 0
    model.onImported = { calls += 1 }
    await model.start(url: url)
    await model.merge()
    XCTAssertEqual(calls, 1)

    executor.outcome = .interrupted
    await model.start(url: url)
    await model.merge()
    XCTAssertEqual(calls, 1, "an interrupted import changed nothing")
  }

  func testStartingTwiceWhileBusyIsIgnored() async {
    let (model, loader) = model()
    let first = Task { await model.start(url: url) }
    await model.start(url: url)
    await first.value
    XCTAssertEqual(loader.ranOnTheMainThread.count, 1)
  }
}

// MARK: - Timing of the live loader (NFR2.21)

@MainActor
final class V2BackupLoaderTimingTests: XCTestCase {
  private var folder: URL!

  override func setUpWithError() throws {
    folder = FileManager.default.temporaryDirectory
      .appendingPathComponent("Loader-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  }

  override func tearDown() async throws {
    try? FileManager.default.removeItem(at: folder)
  }

  private func write(_ data: Data, as name: String) throws -> URL {
    let url = folder.appendingPathComponent(name)
    try data.write(to: url)
    return url
  }

  private func v2File() throws -> URL {
    let document = BackupFixtures.document(
      places: (0..<500).map { BackupFixtures.place("p\($0)") },
      visits: (0..<5_000).map { BackupFixtures.visit("v\($0)", placeId: "p\($0 % 500)") })
    return try write(try BackupFileCodec.encode(document), as: "v3.json")
  }

  private func v1File(version: Int) throws -> URL {
    let places: [[String: Any]] = (0..<500).map {
      ["id": "p\($0)", "name": "Lugar \($0)", "category": "bar", "address": "Rua \($0)",
       "city": "SP", "state": "SP", "tags": ["pizza"], "notes": "", "lat": -23.5, "lng": -46.6,
       "isFavorite": false]
    }
    let visits: [[String: Any]] = (0..<5_000).map {
      ["id": UUID().uuidString, "restaurantId": "p\($0 % 500)",
       "dateVisited": "2026-02-10T20:00:00Z", "rating": 4, "tags": [], "isMatch": true,
       "wouldReturn": true]
    }
    let object: [String: Any] = [
      "schemaVersion": version, "createdAt": "2026-03-01T10:00:00Z", "restaurants": places,
      "visits": visits,
    ]
    return try write(BackupFixtures.json(object), as: "v\(version).json")
  }

  func testEachSchemaLoadsInUnderOneSecond() async throws {
    let cases: [(String, URL, ImportSource)] = [
      ("esquema 1", try v1File(version: 1), .v1),
      ("esquema 2", try v1File(version: 2), .v1),
      ("esquema 3", try v2File(), .v2),
    ]
    for (name, url, source) in cases {
      let started = Date()
      let result = await Task.detached { BackupFileLoader().load(url, localPlaces: []) }.value
      let elapsed = Date().timeIntervalSince(started)
      NSLog("loader %@: %.3f s", name, elapsed)
      guard case .success(let plan) = result else { return XCTFail("\(name) was refused") }
      XCTAssertEqual(plan.source, source, name)
      XCTAssertEqual([plan.placeCount, plan.visitCount], [500, 5_000], name)
      XCTAssertLessThan(elapsed, 1.0, name)
    }
  }

  func testTheLiveLoaderRefusesTheWrongFilesWithTheRightError() throws {
    let loader = BackupFileLoader()
    let broken = try write(Data("nao e json".utf8), as: "broken.json")
    XCTAssertEqual(loader.load(broken, localPlaces: []), .failure(.invalidFile))
    let future = try write(BackupFixtures.json(["schemaVersion": 0]), as: "zero.json")
    XCTAssertEqual(loader.load(future, localPlaces: []), .failure(.unsupportedVersion))
    let missing = folder.appendingPathComponent("nao-existe.json")
    XCTAssertEqual(loader.load(missing, localPlaces: []), .failure(.invalidFile))
  }
}
