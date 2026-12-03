//
//  V2CountTextTests.swift
//  ChooseThereTests
//
//  Plural and fixed phrases (BR25.12, F-15, F-16, F-17).
//

import XCTest

@testable import ChooseThere

final class V2CountTextTests: XCTestCase {
  func testPlacesUseThePluralExceptForOne() {
    XCTAssertEqual(CountText.places(0), "0 lugares")
    XCTAssertEqual(CountText.places(1), "1 lugar")
    XCTAssertEqual(CountText.places(2), "2 lugares")
    XCTAssertEqual(CountText.places(5), "5 lugares")
  }

  func testVisitsUseThePluralExceptForOne() {
    XCTAssertEqual(CountText.visits(0), "0 visitas")
    XCTAssertEqual(CountText.visits(1), "1 visita")
    XCTAssertEqual(CountText.visits(2), "2 visitas")
    XCTAssertEqual(CountText.visits(5), "5 visitas")
  }

  func testMinutesUseThePluralExceptForOne() {
    XCTAssertEqual(CountText.minutes(0), "0 minutos")
    XCTAssertEqual(CountText.minutes(1), "1 minuto")
    XCTAssertEqual(CountText.minutes(2), "2 minutos")
    XCTAssertEqual(CountText.minutes(5), "5 minutos")
  }

  func testDaysUseThePluralExceptForOne() {
    XCTAssertEqual(CountText.days(0), "0 dias")
    XCTAssertEqual(CountText.days(1), "1 dia")
    XCTAssertEqual(CountText.days(2), "2 dias")
    XCTAssertEqual(CountText.days(5), "5 dias")
  }

  func testPluralTakesTheWordsAsGiven() {
    XCTAssertEqual(CountText.plural(1, one: "lugar", other: "lugares"), "1 lugar")
    XCTAssertEqual(CountText.plural(0, one: "lugar", other: "lugares"), "0 lugares")
    XCTAssertEqual(CountText.plural(3, one: "lugar", other: "lugares"), "3 lugares")
  }

  func testTheRepeatLimitSentenceCountsPlacesNotDays() {
    XCTAssertEqual(RepeatLimitText.sentence(0), "Sem pausa: pode repetir qualquer lugar")
    XCTAssertEqual(RepeatLimitText.sentence(1), "Não repetir o último lugar")
    XCTAssertEqual(RepeatLimitText.sentence(2), "Não repetir os últimos 2 lugares")
    XCTAssertEqual(RepeatLimitText.sentence(50), "Não repetir os últimos 50 lugares")
  }

  func testTheDrawHeaderSaysHowManyAreInTheDraw() {
    XCTAssertEqual(DrawAnimation.header(total: 1), "Sorteando entre 1")
    XCTAssertEqual(DrawAnimation.header(total: 3), "Sorteando entre 3")
  }

  func testTheImportOutcomeUsesTheSingularForOne() {
    func message(_ places: Int, _ visits: Int) -> String {
      ImportOutcome(kind: .done, placesWritten: places, visitsWritten: visits).message
    }
    XCTAssertEqual(message(1, 1), "Pronto: 1 lugar e 1 visita.")
    XCTAssertEqual(message(1, 5), "Pronto: 1 lugar e 5 visitas.")
    XCTAssertEqual(message(0, 0), "Pronto: 0 lugares e 0 visitas.")
    XCTAssertEqual(message(5, 1), "Pronto: 5 lugares e 1 visita.")
  }

  func testTheTravelReasonUsesTheSingularForOneMinute() {
    let visit = PlaceVisit(
      id: "v", restaurantId: "a", restaurantName: "A", cuisine: .bar, date: Date(),
      recordedAt: Date(), rating: 3)
    XCTAssertEqual(
      DrawRules.reason(latest: visit, travel: TravelTime(minutes: 1, mode: .driving)),
      "Fica a 1 minuto")
    XCTAssertEqual(
      DrawRules.reason(latest: visit, travel: TravelTime(minutes: 7, mode: .driving)),
      "Fica a 7 minutos")
  }

  func testCallableOffTheMainActor() async {
    let text = await Task.detached {
      CountText.places(2) + RepeatLimitText.sentence(3) + DrawAnimation.header(total: 2)
    }.value
    XCTAssertEqual(text, "2 lugaresNão repetir os últimos 3 lugaresSorteando entre 2")
  }
}
