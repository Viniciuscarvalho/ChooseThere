//
//  V2BackupFilesTests.swift
//  ChooseThereTests
//
//  Reading the chosen file, staging and building the export, and detecting the v1
//  (BR24.1, BR24.5, NFR1.27 to NFR1.29, NFR1.33, NFR1.34, NFR2.24, NFR9.42, NFR9.49).
//

import XCTest

@testable import ChooseThere

final class V2BackupFileReaderTests: XCTestCase {
  final class Source: BackupFileSource, @unchecked Sendable {
    var size: Int?
    var data: Data
    var sizeFails = false
    private(set) var starts = 0
    private(set) var stops = 0
    private(set) var reads = 0

    init(size: Int?, data: Data = Data("{}".utf8)) {
      self.size = size
      self.data = data
    }

    func startAccess() -> Bool { starts += 1; return true }
    func stopAccess() { stops += 1 }
    func byteSize() throws -> Int? {
      if sizeFails { throw CocoaError(.fileReadUnknown) }
      return size
    }
    func readAll() throws -> Data { reads += 1; return data }
  }

  func testItReadsOnceAndClosesTheScope() throws {
    let source = Source(size: 2)
    XCTAssertEqual(try BackupFileReader.read(source), Data("{}".utf8))
    XCTAssertEqual([source.starts, source.stops, source.reads], [1, 1, 1])
  }

  func testItRefusesAFileOverTheLimitBeforeReadingAndStillClosesTheScope() {
    let source = Source(size: BackupLimits.maxBytes + 1)
    XCTAssertThrowsError(try BackupFileReader.read(source)) {
      XCTAssertEqual($0 as? ImportError, .tooLarge)
    }
    XCTAssertEqual(source.reads, 0)
    XCTAssertEqual([source.starts, source.stops], [1, 1])
  }

  func testAnUnreadableSizeIsRefused() {
    let unknown = Source(size: nil)
    XCTAssertThrowsError(try BackupFileReader.read(unknown)) {
      XCTAssertEqual($0 as? ImportError, .invalidFile)
    }
    let failing = Source(size: 2)
    failing.sizeFails = true
    XCTAssertThrowsError(try BackupFileReader.read(failing)) {
      XCTAssertEqual($0 as? ImportError, .invalidFile)
    }
    XCTAssertEqual(unknown.reads + failing.reads, 0)
    XCTAssertEqual([unknown.stops, failing.stops], [1, 1])
  }

  func testAFileThatGrewBetweenTheQueryAndTheReadIsRefused() {
    let source = Source(size: 2, data: Data(count: 100))
    XCTAssertThrowsError(try BackupFileReader.read(source)) {
      XCTAssertEqual($0 as? ImportError, .tooLarge)
    }
    XCTAssertEqual(source.stops, 1)
  }

  func testTheLiveSourceReadsARealFileAndNeverChangesIt() throws {
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("reader-\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: url) }
    try Data("{\"a\":1}".utf8).write(to: url)
    let before = try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date

    XCTAssertEqual(try BackupFileReader.read(URLBackupSource(url: url)), Data("{\"a\":1}".utf8))
    XCTAssertEqual(
      try FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date, before)
    XCTAssertThrowsError(
      try BackupFileReader.read(
        URLBackupSource(url: url.deletingLastPathComponent().appendingPathComponent("nao-existe"))))
  }
}

final class V2ExportStagingTests: XCTestCase {
  private var base: URL!

  override func setUpWithError() throws {
    base = FileManager.default.temporaryDirectory
      .appendingPathComponent("Staging-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
  }

  override func tearDown() {
    try? FileManager.default.removeItem(at: base)
  }

  func testTheFileLivesInTheExportFolderAndIsKeptOutOfTheDeviceBackup() throws {
    let staging = ExportStaging(base: base)
    let url = try staging.makeFile(named: "Escolhe-ai-2026-11-30.json", data: Data("x".utf8))

    XCTAssertEqual(
      url.deletingLastPathComponent().lastPathComponent, ExportStaging.folderName)
    XCTAssertEqual(url.deletingLastPathComponent().deletingLastPathComponent().path, base.path)
    XCTAssertEqual(try Data(contentsOf: url), Data("x".utf8))
    XCTAssertEqual(try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
  }

  /// NFR1.28 is checked on the device: the simulator reports no protection class.
  func testTheFileCarriesTheProtectionClass() throws {
    let url = try ExportStaging(base: base).makeFile(named: "a.json", data: Data("x".utf8))
    let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
    guard let protection = attributes[.protectionKey] as? FileProtectionType else {
      throw XCTSkip("Este ambiente não informa a classe de proteção; conferir NFR1.28 no aparelho.")
    }
    XCTAssertEqual(protection, .completeUntilFirstUserAuthentication)
  }

  func testRemoveDeletesTheFile() throws {
    let staging = ExportStaging(base: base)
    let url = try staging.makeFile(named: "a.json", data: Data("x".utf8))
    staging.remove(url)
    XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    staging.remove(url)  // already gone: nothing happens
  }

  func testSweepAllRemovesWhatWasLeftBehind() throws {
    let staging = ExportStaging(base: base)
    _ = try staging.makeFile(named: "a.json", data: Data("x".utf8))
    _ = try staging.makeFile(named: "b.json", data: Data("y".utf8))
    staging.sweepAll()
    let left = (try? FileManager.default.contentsOfDirectory(atPath: staging.folder.path)) ?? []
    XCTAssertTrue(left.isEmpty)
    staging.sweepAll()  // with no folder at all it is harmless
  }
}

@MainActor
final class V2BackupExporterTests: ImportDataTestCase {
  private let now = Date(timeIntervalSince1970: 1_800_000_000)
  private var staging: ExportStaging { ExportStaging(base: root.appendingPathComponent("tmp")) }

  private func exporter(
    settings: AppSettings = AppSettings(),
    encode: @escaping @Sendable (BackupDocument) throws -> Data = { try BackupFileCodec.encode($0) }
  ) -> BackupExporter {
    let fake = FakeSettings()
    fake.current = settings
    return BackupExporter(
      store: store, settings: fake, staging: staging, now: { [now] in now }, encode: encode)
  }

  private func document(_ url: URL) throws -> BackupDocument {
    guard case .success(.current(let document)) = BackupFileCodec.decode(try Data(contentsOf: url))
    else { throw ImportError.invalidFile }
    return document
  }

  private var stagedFiles: [String] {
    (try? FileManager.default.contentsOfDirectory(atPath: staging.folder.path)) ?? []
  }

  func testTheDocumentHasEverythingAndNoPhoto() throws {
    var settings = AppSettings()
    settings.city = "Recife"
    settings.catalogLoaded = true
    try store.transaction { context in
      try context.upsert(SavedPlace(id: "a", name: "A", cuisine: .bar, wantToGo: true))
      try context.upsert(SavedPlace(id: "b", name: "B", cuisine: .bar, archived: true))
      var withPhoto = BackupFixtures.visit("v1", placeId: "a").value
      withPhoto.photo = Data(repeating: 1, count: 5_000)
      try context.insert(withPhoto)
      try context.insert(BackupFixtures.visit("v2", placeId: "removido").value)
      try context.replacePendingBora(
        with: PendingBora(id: "p", restaurantName: "Bora", cuisine: .bar, createdAt: now))
    }

    let url = try exporter(settings: settings).export()
    let written = try document(url)

    XCTAssertEqual(written.schemaVersion, 3)
    XCTAssertEqual(written.exportedAt, now)
    XCTAssertEqual(written.restaurants.map(\.id).sorted(), ["a", "b"])
    XCTAssertEqual(written.restaurants.first { $0.id == "b" }?.archived, true)
    XCTAssertEqual(written.restaurants.first { $0.id == "a" }?.wantToGo, true)
    XCTAssertEqual(Set(written.visits.map(\.id)), ["v1", "v2"])
    XCTAssertEqual(written.pendingBora?.id, "p")
    XCTAssertEqual(written.settings?.city, "Recife")

    let text = try String(contentsOf: url, encoding: .utf8)
    XCTAssertFalse(text.contains("photo"))
    XCTAssertFalse(text.contains("catalogLoaded"))
    XCTAssertLessThan(try Data(contentsOf: url).count, 5_000 + 4_000, "the photo bytes are not in it")
  }

  func testTheFileNameHasTheDateAndNoPlaceName() throws {
    try store.transaction { try $0.upsert(SavedPlace(id: "a", name: "Restaurante Segredo", cuisine: .bar)) }
    let url = try exporter().export()
    XCTAssertNotNil(
      url.lastPathComponent.range(of: #"^Escolhe-ai-\d{4}-\d{2}-\d{2}\.json$"#, options: .regularExpression))
    XCTAssertFalse(url.lastPathComponent.contains("Segredo"))
  }

  func testExportingNeverChangesTheData() throws {
    try seed()
    let before = try snapshot()
    _ = try exporter().export()
    XCTAssertEqual(try snapshot(), before)
  }

  func testTooManyPlacesOrVisitsFailBeforeWritingAnything() throws {
    try store.transaction { context in
      for index in 0...BackupLimits.maxPlaces {
        try context.upsert(SavedPlace(id: "p\(index)", name: "P", cuisine: .bar))
      }
    }
    XCTAssertThrowsError(try exporter().export()) { XCTAssertEqual($0 as? ExportError, .tooLarge) }
    XCTAssertTrue(stagedFiles.isEmpty)

    try store.transaction { context in
      for index in 0...BackupLimits.maxPlaces { _ = try context.deletePlace(id: "p\(index)") }
      for index in 0...BackupLimits.maxVisits {
        var visit = BackupFixtures.visit("v\(index)").value
        visit.comment = nil
        try context.insert(visit)
      }
    }
    XCTAssertThrowsError(try exporter().export()) { XCTAssertEqual($0 as? ExportError, .tooLarge) }
    XCTAssertTrue(stagedFiles.isEmpty)
  }

  func testNotesThatPassTheByteLimitFailBeforeWriting() throws {
    try store.transaction { context in
      try context.upsert(SavedPlace(id: "a", name: "A", cuisine: .bar))
      var visit = BackupFixtures.visit("big", placeId: "a").value
      visit.comment = String(repeating: "x", count: BackupLimits.maxBytes + 10)
      try context.insert(visit)
    }
    XCTAssertThrowsError(try exporter().export()) { XCTAssertEqual($0 as? ExportError, .tooLarge) }
    XCTAssertTrue(stagedFiles.isEmpty)
  }

  func testAFailureToEncodeLeavesNoFile() throws {
    try seed()
    XCTAssertThrowsError(try exporter(encode: { _ in throw CocoaError(.fileWriteUnknown) }).export()) {
      XCTAssertEqual($0 as? ExportError, .failed)
    }
    XCTAssertTrue(stagedFiles.isEmpty)
  }

  func testTheErrorMessagesAreFixedAndHaveASymbol() {
    for error in [ExportError.tooLarge, .failed] {
      XCTAssertFalse(error.message.isEmpty)
      XCTAssertFalse(error.symbol.isEmpty)
    }
    XCTAssertNotEqual(ExportError.tooLarge.message, ExportError.failed.message)
  }

  func testTheLargestAcceptedVolumeRoundTripsAndFitsTheLimit() throws {
    try store.transaction { context in
      for index in 0..<1_000 {
        try context.upsert(
          SavedPlace(
            id: "place-\(index)", name: "Restaurante número \(index)", cuisine: .italiana,
            category: "italian", tags: ["pizza", "massa"], address: "Rua das Flores, \(index)",
            neighborhood: "Centro", latitude: -23.5, longitude: -46.6,
            links: ["https://example.com/\(index)"], phone: "11999990000", instagram: "@r\(index)"))
      }
      for index in 0..<20_000 {
        var visit = BackupFixtures.visit("visit-\(index)", placeId: "place-\(index % 1_000)").value
        visit.comment = "Gostei bastante do lugar, voltaria na próxima semana."
        try context.insert(visit)
      }
    }

    let started = Date()
    let url = try exporter().export()
    let data = try Data(contentsOf: url)
    NSLog("largest volume: %d bytes in %.2f s", data.count, Date().timeIntervalSince(started))

    XCTAssertLessThan(data.count, BackupLimits.maxBytes * 6 / 10, "the size stays under 60% of the limit")
    guard case .success(let content) = BackupFileCodec.decode(data) else {
      return XCTFail("the importer did not accept it")
    }
    XCTAssertNil(BackupValidator.validate(content, byteCount: data.count))
  }
}

final class V2V1DetectionTests: XCTestCase {
  final class Probe: V1Probing, @unchecked Sendable {
    var files: Set<String> = []
    var keys: Set<String> = []
    var fails = false

    func fileExists(at url: URL) throws -> Bool {
      if fails { throw CocoaError(.fileReadUnknown) }
      return files.contains(url.lastPathComponent)
    }

    func hasKey(_ key: String) throws -> Bool {
      if fails { throw CocoaError(.fileReadUnknown) }
      return keys.contains(key)
    }
  }

  private let support = URL(fileURLWithPath: "/tmp/support")

  func testTheV1FileAloneIsEnough() {
    let probe = Probe()
    probe.files = ["default.store"]
    XCTAssertTrue(V1Detection(probe: probe, applicationSupport: support).hasV1Data())
  }

  func testAnyV1SettingsKeyIsEnough() {
    for key in V1Detection.settingsKeys {
      let probe = Probe()
      probe.keys = [key]
      XCTAssertTrue(V1Detection(probe: probe, applicationSupport: support).hasV1Data(), key)
    }
    XCTAssertEqual(
      Set(V1Detection.settingsKeys),
      ["hasCityOnboardingCompleted", "selectedCityKey", "learningEnabled", "hasSeenOnboarding"])
  }

  func testNothingMeansNoV1Data() {
    XCTAssertFalse(V1Detection(probe: Probe(), applicationSupport: support).hasV1Data())
  }

  func testASystemErrorIsFalse() {
    let probe = Probe()
    probe.files = ["default.store"]
    probe.fails = true
    XCTAssertFalse(V1Detection(probe: probe, applicationSupport: support).hasV1Data())
  }

  func testItAnswersFast() {
    let probe = Probe()
    probe.files = ["default.store"]
    let started = Date()
    _ = V1Detection(probe: probe, applicationSupport: support).hasV1Data()
    XCTAssertLessThan(Date().timeIntervalSince(started), 0.5, "the target is 50 ms; measured on a device")
  }

  func testTheSystemProbeChangesNothingInTheFolderOrTheDefaults() throws {
    let folder = FileManager.default.temporaryDirectory
      .appendingPathComponent("V1Folder-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let storeFile = folder.appendingPathComponent("default.store")
    try Data("conteudo da v1".utf8).write(to: storeFile)
    let defaults = try XCTUnwrap(UserDefaults(suiteName: "V1Detection-\(UUID().uuidString)"))
    defaults.set(true, forKey: "hasSeenOnboarding")

    func state() throws -> String {
      let attributes = try FileManager.default.attributesOfItem(atPath: storeFile.path)
      let folderDate = try FileManager.default.attributesOfItem(atPath: folder.path)[.modificationDate]
      return "\(try Data(contentsOf: storeFile))|\(String(describing: attributes[.modificationDate]))|\(String(describing: folderDate))|\(defaults.dictionaryRepresentation().count)"
    }
    let before = try state()
    let detection = V1Detection(
      probe: SystemV1Probe(defaults: defaults), applicationSupport: folder)

    XCTAssertTrue(detection.hasV1Data())
    XCTAssertEqual(try state(), before)
  }

  func testTheV2StoreOpensNormallyWithV1DataPresent() async throws {
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("V1Present-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    try Data("v1".utf8).write(to: root.appendingPathComponent("default.store"))

    let ok = await MainActor.run { (try? DataStore(applicationSupport: root)) != nil }
    XCTAssertTrue(ok)
    XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("default.store")), Data("v1".utf8))
  }
}
