//
//  RestaurantSeederTests.swift
//  ChooseThereTests
//

import SwiftData
import XCTest

@testable import ChooseThere

/// Covers the regression this rewrite exists to fix: the old seeder force-deleted every
/// restaurant (including user-created ones) whenever the row count fell between 1 and
/// 99. These tests pin down the replacement's two guarantees — user/Apple-Maps rows are
/// never touched by the seed upsert, and a seed row the user deleted (archived) is never
/// resurrected by it.
@MainActor
final class RestaurantSeederTests: XCTestCase {
  private var context: ModelContext!
  private var container: ModelContainer!

  override func setUp() async throws {
    try await super.setUp()
    let schema = Schema([RestaurantModel.self, VisitModel.self])
    let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
    container = try! ModelContainer(for: schema, configurations: [configuration])
    context = ModelContext(container)
    AppSettingsStorage.resetAll()
  }

  override func tearDown() async throws {
    context = nil
    container = nil
    AppSettingsStorage.resetAll()
    try await super.tearDown()
  }

  // MARK: - Helpers

  private func countAll() -> Int {
    (try? context.fetchCount(FetchDescriptor<RestaurantModel>())) ?? 0
  }

  private func fetch(id: String) -> RestaurantModel? {
    var descriptor = FetchDescriptor<RestaurantModel>(predicate: #Predicate { $0.id == id })
    descriptor.fetchLimit = 1
    return try? context.fetch(descriptor).first
  }

  private func anySeedRow() throws -> RestaurantModel? {
    try context.fetch(FetchDescriptor<RestaurantModel>())
      .first { $0.origin == RestaurantOrigin.seed.rawValue }
  }

  @discardableResult
  private func insertUserRestaurant(
    id: String = "user-1",
    name: String = "Meu Restaurante",
    isFavorite: Bool = false
  ) -> RestaurantModel {
    let model = RestaurantModel(
      id: id,
      name: name,
      category: "italian",
      address: "Rua do Usuário",
      city: "São Paulo",
      state: "SP",
      tags: [],
      notes: "",
      externalLink: nil,
      lat: -23.55,
      lng: -46.63,
      isFavorite: isFavorite,
      origin: RestaurantOrigin.user.rawValue
    )
    context.insert(model)
    try! context.save()
    return model
  }

  // MARK: - Fresh install / version gating

  func testSeedIfNeeded_FreshInstall_InsertsBundledRestaurants() {
    XCTAssertEqual(countAll(), 0)

    RestaurantSeeder.seedIfNeeded(context: context)

    XCTAssertGreaterThan(
      countAll(), 0,
      "expected Restaurants.json (or the embedded fallback) to seed at least one restaurant"
    )
    XCTAssertEqual(AppSettingsStorage.seedVersion, RestaurantSeeder.currentSeedVersion)
  }

  func testSeedIfNeeded_AlreadyAtCurrentVersion_IsANoOp() {
    AppSettingsStorage.seedVersion = RestaurantSeeder.currentSeedVersion

    RestaurantSeeder.seedIfNeeded(context: context)

    XCTAssertEqual(
      countAll(), 0,
      "seedIfNeeded must skip entirely once this install is already at the current seed version"
    )
  }

  // MARK: - User-created restaurants survive the upsert

  func testUpsert_PreservesUserCreatedRestaurant() {
    insertUserRestaurant()
    XCTAssertEqual(countAll(), 1)

    RestaurantSeeder.upsertFromJSON(context: context)

    XCTAssertNotNil(fetch(id: "user-1"), "a user-created restaurant must survive the seed upsert")
    XCTAssertGreaterThan(countAll(), 1, "seed restaurants should also have been inserted alongside it")
  }

  func testUpsert_NeverModifiesUserCreatedRestaurantFields() {
    insertUserRestaurant(name: "Nome Original", isFavorite: true)

    RestaurantSeeder.upsertFromJSON(context: context)

    let model = fetch(id: "user-1")
    XCTAssertEqual(model?.name, "Nome Original")
    XCTAssertEqual(model?.isFavorite, true)
    XCTAssertEqual(model?.origin, RestaurantOrigin.user.rawValue)
  }

  func testUpsert_RunTwice_DoesNotDuplicateSeedRestaurants() {
    RestaurantSeeder.upsertFromJSON(context: context)
    let firstCount = countAll()
    XCTAssertGreaterThan(firstCount, 0)

    RestaurantSeeder.upsertFromJSON(context: context)

    XCTAssertEqual(countAll(), firstCount, "running the upsert twice must update in place, not duplicate rows")
  }

  // MARK: - Archived seed rows are never resurrected by the automatic upsert

  func testUpsert_DoesNotUnarchiveADeletedSeedRestaurant() throws {
    RestaurantSeeder.upsertFromJSON(context: context)
    guard let seedRow = try anySeedRow() else {
      XCTFail("expected at least one seed-origin restaurant after the initial upsert")
      return
    }
    let seedId = seedRow.id

    // Simulate the user deleting it: the repository archives seed-origin rows rather
    // than hard-deleting them.
    let repository = SwiftDataRestaurantRepository(context: context)
    try repository.delete(id: seedId)
    XCTAssertEqual(fetch(id: seedId)?.isArchived, true)

    // Re-running the upsert (as a future seedVersion bump would trigger on next launch)
    // must refresh curatorial fields but must NOT bring it back into visibility.
    RestaurantSeeder.upsertFromJSON(context: context)

    XCTAssertEqual(
      fetch(id: seedId)?.isArchived, true,
      "an archived seed restaurant must never be resurrected by the automatic upsert"
    )
    let visibleRestaurants = try repository.fetchAll()
    XCTAssertFalse(
      visibleRestaurants.contains { $0.id == seedId },
      "an archived restaurant must not appear in fetchAll()"
    )
  }

  // MARK: - forceReseed preserves non-seed rows

  func testForceReseed_PreservesUserCreatedRestaurant() {
    insertUserRestaurant()
    RestaurantSeeder.upsertFromJSON(context: context) // establish the seed catalog first

    RestaurantSeeder.forceReseed(context: context)

    XCTAssertNotNil(fetch(id: "user-1"), "forceReseed must never delete a user-created restaurant")
  }

  func testForceReseed_RefreshesSeedRestaurantsBackToBundledValues() throws {
    RestaurantSeeder.upsertFromJSON(context: context)
    guard let seedRow = try anySeedRow() else {
      XCTFail("expected at least one seed-origin restaurant")
      return
    }
    let seedId = seedRow.id
    let originalName = seedRow.name

    // Simulate local drift (shouldn't normally happen, but forceReseed should still
    // correct it) by mutating a curatorial field directly.
    seedRow.name = "Nome Adulterado Para Teste"
    try context.save()

    RestaurantSeeder.forceReseed(context: context)

    XCTAssertEqual(fetch(id: seedId)?.name, originalName)
  }

  func testForceReseed_DoesNotDeleteUserRestaurantsEvenWhenManySeedRowsExist() {
    // Guard against a regression to the old "count 1-99 -> delete everything" behavior:
    // forceReseed must scope its delete to `origin == "seed"` no matter how many rows
    // of each origin exist.
    insertUserRestaurant(id: "user-1", name: "A")
    insertUserRestaurant(id: "user-2", name: "B")
    RestaurantSeeder.upsertFromJSON(context: context)

    RestaurantSeeder.forceReseed(context: context)

    XCTAssertNotNil(fetch(id: "user-1"))
    XCTAssertNotNil(fetch(id: "user-2"))
  }
}
