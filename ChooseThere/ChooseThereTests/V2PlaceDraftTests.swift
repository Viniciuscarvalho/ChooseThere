//
//  V2PlaceDraftTests.swift
//  ChooseThereTests
//
//  The editor's rules: only the name is required, the first cuisine, links, Instagram,
//  the same-place warning and the identity kept when editing (BR17.1, BR17.3, BR17.4,
//  BR17.6, NFR1.19, NFR1.20).
//

import XCTest

@testable import ChooseThere

final class V2PlaceDraftTests: XCTestCase {
  private let here = Coordinate(latitude: -23.5614, longitude: -46.6559)

  private func saved(
    _ id: String = "p1", _ name: String = "Casa do Pão", address: String? = "Rua A, 1",
    position: Coordinate? = Coordinate(latitude: -23.5614, longitude: -46.6559),
    archived: Bool = false
  ) -> SavedPlace {
    SavedPlace(
      id: id, name: name, cuisine: .brunch, category: "padaria", tags: ["pão"], address: address,
      neighborhood: "Pinheiros", city: "Campinas", latitude: position?.latitude,
      longitude: position?.longitude, links: ["https://casa.example"], phone: "11 99999-0000",
      instagram: "casadopao", wantToGo: true, origin: .nearby, archived: archived)
  }

  // MARK: - Name (BR17.1)

  func testOnlyTheNameIsRequired() {
    var draft = PlaceDraft()
    XCTAssertFalse(PlaceDraftRules.canSave(draft))
    XCTAssertEqual(PlaceDraftRules.issues(draft), [.nameMissing])

    draft.name = "   \n "
    XCTAssertFalse(PlaceDraftRules.canSave(draft), "spaces are not a name")

    draft.name = " Bar do Zé "
    XCTAssertTrue(PlaceDraftRules.canSave(draft))
    XCTAssertEqual(PlaceDraftRules.issues(draft), [])
  }

  // MARK: - Cuisine (BR17.1, BR1.2)

  func testTheFirstCuisineComesFromTheNameAndDefaultsToOutros() {
    var draft = PlaceDraft()
    draft.name = "Sushi Yassu"
    XCTAssertEqual(draft.resolvedCuisine, .japonesa)

    draft.name = "Casa do Zé"
    XCTAssertEqual(draft.resolvedCuisine, .outros)

    draft.name = ""
    XCTAssertEqual(draft.resolvedCuisine, .outros)
  }

  func testAChosenCuisineWinsOverTheName() {
    var draft = PlaceDraft()
    draft.name = "Sushi Yassu"
    draft.cuisine = .bar

    XCTAssertEqual(draft.resolvedCuisine, .bar)
  }

  // MARK: - Instagram (BR17.4, NFR1.19)

  func testInstagramAcceptsHandleWithOrWithoutAtAndProfileLinks() {
    XCTAssertEqual(InstagramRules.parse("@casa.do_pao"), .valid("casa.do_pao"))
    XCTAssertEqual(InstagramRules.parse(" casa "), .valid("casa"))
    XCTAssertEqual(InstagramRules.parse("https://www.instagram.com/casa/"), .valid("casa"))
    XCTAssertEqual(InstagramRules.parse("https://instagram.com/casa"), .valid("casa"))
    XCTAssertEqual(InstagramRules.parse(""), .empty)
    XCTAssertEqual(InstagramRules.parse("   "), .empty)
  }

  func testInstagramRejectsWhatIsNotAProfile() {
    XCTAssertEqual(InstagramRules.parse("dois nomes"), .invalid)
    XCTAssertEqual(InstagramRules.parse("http://instagram.com/casa"), .invalid)
    XCTAssertEqual(InstagramRules.parse("https://evil.example/casa"), .invalid)
    XCTAssertEqual(InstagramRules.parse("https://instagram.com/p/abc"), .invalid)
    XCTAssertEqual(InstagramRules.parse("javascript:alert(1)"), .invalid)
    XCTAssertEqual(InstagramRules.parse("@"), .invalid)
  }

  func testTheProfileLinkOpensOnlyTheProfile() {
    XCTAssertEqual(
      InstagramRules.profileURL("casa")?.absoluteString, "https://www.instagram.com/casa")
    XCTAssertNil(InstagramRules.profileURL(""))
  }

  func testAnInvalidInstagramBlocksSavingWithAReason() {
    var draft = PlaceDraft()
    draft.name = "Casa"
    draft.instagram = "dois nomes"

    XCTAssertEqual(PlaceDraftRules.issues(draft), [.instagramInvalid])
    XCTAssertFalse(PlaceDraftRules.canSave(draft))
  }

  // MARK: - Links (NFR1.20)

  func testOnlyHttpsLinksAreKeptAndTheRestBlocksSaving() {
    var draft = PlaceDraft()
    draft.name = "Casa"
    draft.links = [" https://casa.example/menu ", "", "http://inseguro.example"]

    XCTAssertEqual(PlaceDraftRules.issues(draft), [.linkInvalid])

    draft.links = [" https://casa.example/menu ", ""]
    XCTAssertEqual(PlaceDraftRules.issues(draft), [])
    XCTAssertEqual(
      PlaceDraftRules.place(from: draft, position: nil, city: "São Paulo").links,
      ["https://casa.example/menu"])
  }

  func testAnOnlyAddressedPlaceNeedsNoLinkPhoneOrInstagram() {
    var draft = PlaceDraft()
    draft.name = "Casa"

    let place = PlaceDraftRules.place(from: draft, position: nil, city: "Campinas")

    XCTAssertEqual(place.name, "Casa")
    XCTAssertNil(place.address)
    XCTAssertNil(place.phone)
    XCTAssertNil(place.instagram)
    XCTAssertEqual(place.links, [])
    XCTAssertEqual(place.city, "Campinas")
    XCTAssertEqual(place.origin, .manual)
    XCTAssertFalse(place.wantToGo)
    XCTAssertTrue(place.id.hasPrefix("manual-"))
    XCTAssertNil(place.latitude)
    XCTAssertNil(place.longitude)
  }

  func testTheFieldsAreTrimmedAndTheHandleStoredWithoutAt() {
    var draft = PlaceDraft()
    draft.name = "  Casa  "
    draft.address = "  Rua B, 2 "
    draft.phone = " 11 4000-1000 "
    draft.instagram = "@casa"

    let place = PlaceDraftRules.place(from: draft, position: here, city: "São Paulo")

    XCTAssertEqual(place.name, "Casa")
    XCTAssertEqual(place.address, "Rua B, 2")
    XCTAssertEqual(place.phone, "11 4000-1000")
    XCTAssertEqual(place.instagram, "casa")
    XCTAssertEqual(place.latitude, here.latitude)
    XCTAssertEqual(place.longitude, here.longitude)
  }

  // MARK: - Same place (BR17.3)

  func testASimilarPlaceCloseByIsFoundWhenThereIsAPosition() {
    var draft = PlaceDraft()
    draft.name = "Casa do Pão Pinheiros"

    let found = PlaceDraftRules.duplicate(of: draft, position: here, in: [saved()])

    XCTAssertEqual(found?.id, "p1")
  }

  func testWithoutAPositionThereIsNoComparison() {
    var draft = PlaceDraft()
    draft.name = "Casa do Pão"

    XCTAssertNil(PlaceDraftRules.duplicate(of: draft, position: nil, in: [saved()]))
  }

  func testAFarAwayPlaceWithTheSameNameIsNotADuplicate() {
    var draft = PlaceDraft()
    draft.name = "Casa do Pão"
    let far = Coordinate(latitude: -23.60, longitude: -46.70)

    XCTAssertNil(PlaceDraftRules.duplicate(of: draft, position: far, in: [saved()]))
  }

  func testEditingNeverComparesAPlaceWithItself() {
    let draft = PlaceDraft(editing: saved())

    XCTAssertNil(PlaceDraftRules.duplicate(of: draft, position: here, in: [saved()]))
    XCTAssertEqual(
      PlaceDraftRules.duplicate(of: draft, position: here, in: [saved(), saved("p2")])?.id, "p2")
  }

  func testArchivedPlacesAreNotDuplicates() {
    var draft = PlaceDraft()
    draft.name = "Casa do Pão"

    XCTAssertNil(
      PlaceDraftRules.duplicate(of: draft, position: here, in: [saved(archived: true)]))
  }

  // MARK: - Position (BR17.2)

  func testAPositionIsNeededForANewPlaceOrAChangedAddress() {
    var draft = PlaceDraft()
    draft.name = "Casa"
    XCTAssertTrue(PlaceDraftRules.needsPosition(draft), "new place")

    var editing = PlaceDraft(editing: saved())
    XCTAssertFalse(PlaceDraftRules.needsPosition(editing), "nothing changed")

    editing.name = "Casa Nova"
    XCTAssertFalse(PlaceDraftRules.needsPosition(editing), "the name alone keeps the position")

    editing.address = " Rua A, 1 "
    XCTAssertFalse(PlaceDraftRules.needsPosition(editing), "same address, only spaces")

    editing.address = "Rua C, 3"
    XCTAssertTrue(PlaceDraftRules.needsPosition(editing))
  }

  // MARK: - Identity (BR17.6)

  func testEditingKeepsIdentityAndEverythingTheEditorDoesNotShow() {
    var draft = PlaceDraft(editing: saved())
    draft.name = "Casa do Pão 2"
    draft.cuisine = .bar

    let place = PlaceDraftRules.place(from: draft, position: nil, city: "São Paulo")

    XCTAssertEqual(place.id, "p1")
    XCTAssertEqual(place.origin, .nearby)
    XCTAssertTrue(place.wantToGo)
    XCTAssertEqual(place.category, "padaria")
    XCTAssertEqual(place.tags, ["pão"])
    XCTAssertEqual(place.neighborhood, "Pinheiros")
    XCTAssertEqual(place.city, "Campinas", "the city of the place stays")
    XCTAssertEqual(place.name, "Casa do Pão 2")
    XCTAssertEqual(place.cuisine, .bar)
    XCTAssertEqual(place.latitude, here.latitude, "address unchanged keeps the position")
  }

  func testTheDraftOfAPlaceShowsItsValues() {
    let draft = PlaceDraft(editing: saved())

    XCTAssertEqual(draft.name, "Casa do Pão")
    XCTAssertEqual(draft.cuisine, .brunch)
    XCTAssertEqual(draft.address, "Rua A, 1")
    XCTAssertEqual(draft.phone, "11 99999-0000")
    XCTAssertEqual(draft.links, ["https://casa.example"])
    XCTAssertEqual(draft.instagram, "casadopao")
    XCTAssertTrue(draft.isEditing)
    XCTAssertFalse(PlaceDraft().isEditing)
  }

  func testAChangedAddressTakesTheNewPositionOrNoneAtAll() {
    var draft = PlaceDraft(editing: saved())
    draft.address = "Rua C, 3"
    let moved = Coordinate(latitude: -23.5, longitude: -46.6)

    let withNew = PlaceDraftRules.place(from: draft, position: moved, city: "São Paulo")
    XCTAssertEqual(withNew.latitude, moved.latitude)
    XCTAssertEqual(withNew.longitude, moved.longitude)

    let without = PlaceDraftRules.place(from: draft, position: nil, city: "São Paulo")
    XCTAssertNil(without.latitude, "an old position never stays with a new address")
    XCTAssertNil(without.longitude)
  }

  func testClearingTheAddressOfAPlaceDropsTheOldPosition() {
    var draft = PlaceDraft(editing: saved())
    draft.address = "  "

    let place = PlaceDraftRules.place(from: draft, position: nil, city: "São Paulo")

    XCTAssertNil(place.address)
    XCTAssertNil(place.latitude)
    XCTAssertNil(place.longitude)
  }
}
