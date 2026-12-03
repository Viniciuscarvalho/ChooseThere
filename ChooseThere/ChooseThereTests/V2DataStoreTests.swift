//
//  V2DataStoreTests.swift
//  ChooseThereTests
//
//  Records, the v2 folder and all-or-nothing transactions (BR1.3, BR4.1, NFR1.3, NFR1.9, NFR5.3).
//

import class SwiftData.ModelContext
import struct SwiftData.FetchDescriptor
import XCTest

@testable import ChooseThere

@MainActor
final class V2DataStoreTests: XCTestCase {
  private var root: URL!

  override func setUp() async throws {
    try await super.setUp()
    root = FileManager.default.temporaryDirectory
      .appendingPathComponent("V2DataStoreTests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  }

  override func tearDown() async throws {
    try? FileManager.default.removeItem(at: root)
    try await super.tearDown()
  }

  // MARK: - Records

  func testPlaceSurvivesReopeningWithEveryField() throws {
    let place = SavedPlace(
      id: "a", name: "Casa A", cuisine: .japonesa, category: "japanese", tags: ["sushi"],
      address: "Rua 1", neighborhood: "Pinheiros", city: "São Paulo",
      latitude: -23.56, longitude: -46.65, links: ["https://example.com"],
      phone: "11", instagram: "@a", wantToGo: true, origin: .manual, archived: true)

    try DataStore(applicationSupport: root).transaction { try $0.upsert(place) }
    let reopened = try DataStore(applicationSupport: root).read { try $0.places() }

    XCTAssertEqual(reopened, [place])
  }

  func testUpsertingTheSameIdDoesNotDuplicate() throws {
    let store = try DataStore(applicationSupport: root)
    try store.transaction { try $0.upsert(SavedPlace(id: "a", name: "Antes", cuisine: .bar)) }
    try store.transaction { try $0.upsert(SavedPlace(id: "a", name: "Depois", cuisine: .bar)) }

    XCTAssertEqual(try store.read { try $0.places() }.map(\.name), ["Depois"])
  }

  func testVisitKeepsRecordedAtAndPhoto() throws {
    let photo = Data(repeating: 7, count: 300_000)
    let visit = PlaceVisit(
      id: "v", restaurantId: "a", restaurantName: "Casa A", latitude: -23.5, longitude: -46.6,
      cuisine: .italiana, tagsOfPlace: ["pizza"], date: Date(timeIntervalSince1970: 1_000_000),
      recordedAt: Date(timeIntervalSince1970: 1_000_500), rating: 5, wouldReturn: .maybe,
      matched: false, tags: [.comidaIncrivel, .demorou], comment: "bom", photo: photo)

    try DataStore(applicationSupport: root).transaction { try $0.insert(visit) }
    let reopened = try DataStore(applicationSupport: root).read { try $0.visits() }

    XCTAssertEqual(reopened, [visit])
  }

  func testOnlyOnePendingBoraIsKept() throws {
    let store = try DataStore(applicationSupport: root)
    let first = PendingBora(id: "1", restaurantId: "a", restaurantName: "A", cuisine: .bar, createdAt: .now)
    let second = PendingBora(id: "2", restaurantId: "b", restaurantName: "B", cuisine: .bar, createdAt: .now)

    try store.transaction { try $0.replacePendingBora(with: first) }
    try store.transaction { try $0.replacePendingBora(with: second) }
    XCTAssertEqual(try store.read { try $0.pendingBora()?.id }, "2")

    try store.transaction { try $0.replacePendingBora(with: nil) }
    XCTAssertNil(try store.read { try $0.pendingBora() })
  }

  // MARK: - Folder

  func testV2FolderIsBackedUpAndProtectionIsApplied() throws {
    var protected: [String] = []
    let store = try DataStore(applicationSupport: root, protect: { protected.append($0.lastPathComponent) })
    try store.transaction { try $0.upsert(SavedPlace(id: "a", name: "A", cuisine: .bar)) }
    let folder = root.appendingPathComponent("EscolheAiV2", isDirectory: true)
    let storeFile = folder.appendingPathComponent("EscolheAi.store")

    XCTAssertTrue(FileManager.default.fileExists(atPath: storeFile.path))
    for url in [folder, storeFile] {
      let values = try url.resourceValues(forKeys: [.isExcludedFromBackupKey])
      XCTAssertEqual(values.isExcludedFromBackup, false, url.lastPathComponent)
    }
    XCTAssertTrue(protected.contains("EscolheAiV2"))
    XCTAssertTrue(protected.contains("EscolheAi.store"))
  }

  /// NFR1.4 is checked on the device: the simulator has no data protection and reports none.
  func testV2FilesCarryTheProtectionClass() throws {
    _ = try DataStore(applicationSupport: root)
    let folder = root.appendingPathComponent("EscolheAiV2", isDirectory: true)

    for url in [folder, folder.appendingPathComponent("EscolheAi.store")] {
      let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
      guard let protection = attributes[.protectionKey] as? FileProtectionType else {
        throw XCTSkip("Este ambiente não informa a classe de proteção; conferir NFR1.4 no aparelho.")
      }
      XCTAssertEqual(protection, .completeUntilFirstUserAuthentication, url.lastPathComponent)
    }
  }

  func testV1FilesAreLeftUntouched() throws {
    let v1 = ["default.store", "default.store-shm", "default.store-wal"].map {
      root.appendingPathComponent($0)
    }
    for url in v1 { try Data("v1 \(url.lastPathComponent)".utf8).write(to: url) }

    let store = try DataStore(applicationSupport: root)
    try store.transaction { try $0.upsert(SavedPlace(id: "a", name: "A", cuisine: .bar)) }

    for url in v1 {
      XCTAssertEqual(try Data(contentsOf: url), Data("v1 \(url.lastPathComponent)".utf8))
    }
  }

  // MARK: - Transactions and failures

  func testTransactionIsAllOrNothing() throws {
    struct Boom: Error {}
    let store = try DataStore(applicationSupport: root)

    XCTAssertThrowsError(
      try store.transaction { context in
        try context.upsert(SavedPlace(id: "a", name: "A", cuisine: .bar))
        throw Boom()
      }
    ) { XCTAssertEqual($0 as? DataStoreError, .writeFailed) }

    XCTAssertEqual(try store.read { try $0.places() }, [])
  }

  func testFailedSaveWritesNothing() throws {
    struct DiskFull: Error {}
    let store = try DataStore(applicationSupport: root, save: { _ in throw DiskFull() })

    XCTAssertThrowsError(
      try store.transaction { try $0.upsert(SavedPlace(id: "a", name: "A", cuisine: .bar)) }
    ) { XCTAssertEqual($0 as? DataStoreError, .writeFailed) }

    XCTAssertEqual(try DataStore(applicationSupport: root).read { try $0.places() }, [])
  }

  /// NFR9.4: a store file that is not a database leads to recovery, never to a crash.
  func testACorruptedStoreFileReportsOpenFailedAndRecoveryReopens() throws {
    let folder = root.appendingPathComponent("EscolheAiV2", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    // Large enough that SQLite cannot take it for a new, empty database.
    try Data(repeating: 0x5A, count: 64 * 1024)
      .write(to: folder.appendingPathComponent("EscolheAi.store"))

    XCTAssertThrowsError(try DataStore(applicationSupport: root)) {
      XCTAssertEqual($0 as? DataStoreError, .openFailed)
    }

    try StoreRecovery.erase(applicationSupport: root, settings: FakeSettings())
    let store = try DataStore(applicationSupport: root)
    try store.transaction { try $0.upsert(SavedPlace(id: "a", name: "A", cuisine: .bar)) }
    XCTAssertEqual(try store.read { try $0.places() }.map(\.id), ["a"])
  }

  /// The data is intact when only the protection class cannot be set, so the person must
  /// not be sent to recovery, which offers to erase it.
  func testAFailureToApplyProtectionDoesNotStopTheStore() throws {
    struct Denied: Error {}
    var attempted: [String] = []
    var reported = 0

    let store = try DataStore(
      applicationSupport: root,
      protect: { url in
        attempted.append(url.lastPathComponent)
        throw Denied()
      },
      protectionFailed: { _ in reported += 1 })
    try store.transaction { try $0.upsert(SavedPlace(id: "a", name: "A", cuisine: .bar)) }

    XCTAssertEqual(try store.read { try $0.places() }.map(\.id), ["a"])
    XCTAssertTrue(attempted.contains("EscolheAi.store"), "one failure does not skip the others")
    XCTAssertEqual(reported, attempted.count, "every failure is reported")
  }

  // MARK: - Import support (u6)

  /// The three records are made away from the main actor by the import writer: this does
  /// not compile if any of them belongs to it (decision (a)).
  func testTheRecordsAreMadeOutsideTheMainActor() async {
    let made = await Task.detached { () -> (String, String, String) in
      let place = PlaceRecord(SavedPlace(id: "a", name: "A", cuisine: .bar))
      let visit = VisitRecord(BackupFixtures.visit("v").value)
      let pending = PendingBoraRecord(
        PendingBora(id: "p", restaurantName: "P", cuisine: .bar, createdAt: .now))
      return (place.value.id, visit.value(includingPhoto: false).id, pending.value.id)
    }.value
    XCTAssertEqual(made.0 + made.1 + made.2, "avp")
  }

  func testTheContainerIsReadFromOutsideTheMainActor() async throws {
    let container = try DataStore(applicationSupport: root).container
    let count = await Task.detached {
      (try? ModelContext(container).fetchCount(FetchDescriptor<PlaceRecord>())) ?? -1
    }.value
    XCTAssertEqual(count, 0)
  }

  func testUnopenableFileReportsOpenFailed() throws {
    // A plain file where the v2 folder should be makes the store impossible to create.
    try Data().write(to: root.appendingPathComponent("EscolheAiV2"))

    XCTAssertThrowsError(try DataStore(applicationSupport: root)) {
      XCTAssertEqual($0 as? DataStoreError, .openFailed)
    }
  }

  // MARK: - Counting rated visits (u7)

  private func ratedVisit(_ id: String, rating: Int, photo: Data? = nil) -> PlaceVisit {
    PlaceVisit(
      id: id, restaurantId: "a", restaurantName: "A", cuisine: .bar, date: .now,
      recordedAt: .now, rating: rating, photo: photo)
  }

  func testCountVisitsIsZeroWithNoVisits() throws {
    let store = try DataStore(applicationSupport: root)
    XCTAssertEqual(try store.read { try $0.countVisits(minRating: 4) }, 0)
  }

  func testCountVisitsCountsFromTheBoundary() throws {
    let store = try DataStore(applicationSupport: root)
    try store.transaction { context in
      try context.insert(ratedVisit("three", rating: 3))
      try context.insert(ratedVisit("four", rating: 4))
      try context.insert(ratedVisit("five", rating: 5))
    }
    XCTAssertEqual(try store.read { try $0.countVisits(minRating: 4) }, 2)
    XCTAssertEqual(try store.read { try $0.countVisits(minRating: 3) }, 3)
    XCTAssertEqual(try store.read { try $0.countVisits(minRating: 5) }, 1)
  }

  func testCountVisitsOfOneThreeIsZeroAndOfOneFourIsOne() throws {
    let store = try DataStore(applicationSupport: root)
    try store.transaction { try $0.insert(ratedVisit("three", rating: 3)) }
    XCTAssertEqual(try store.read { try $0.countVisits(minRating: 4) }, 0)
    try store.transaction { try $0.insert(ratedVisit("four", rating: 4)) }
    XCTAssertEqual(try store.read { try $0.countVisits(minRating: 4) }, 1)
  }

  func testCountVisitsDoesNotNeedThePhotos() throws {
    let store = try DataStore(applicationSupport: root)
    try store.transaction {
      try $0.insert(ratedVisit("big", rating: 5, photo: Data(repeating: 1, count: 300_000)))
    }
    XCTAssertEqual(try store.read { try $0.countVisits(minRating: 4) }, 1)
  }
}
