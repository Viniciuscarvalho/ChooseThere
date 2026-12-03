//
//  V2AccessibilityRulesTests.swift
//  ChooseThereTests
//
//  Motion, large text and announcements as pure rules (BR25.5 to BR25.7, F-01 to F-04,
//  F-07, F-08, F-09).
//

import SwiftUI
import XCTest

@testable import ChooseThere

final class V2MotionTests: XCTestCase {
  func testReduceMotionTurnsTheRevealOff() {
    XCTAssertNil(DrawAnimation.curve(reduceMotion: true))
  }

  func testWithoutReduceMotionTheRevealKeepsItsCurve() {
    XCTAssertEqual(
      DrawAnimation.curve(reduceMotion: false),
      .easeInOut(duration: DrawAnimation.end - DrawAnimation.result))
  }

  func testTheQuickCurvesFollowTheSameSwitch() {
    XCTAssertNil(DrawAnimation.quick(reduceMotion: true, duration: 0.12))
    XCTAssertEqual(DrawAnimation.quick(reduceMotion: false, duration: 0.12), .easeOut(duration: 0.12))
  }

  func testCallableOffTheMainActor() async {
    let off = await Task.detached { DrawAnimation.curve(reduceMotion: true) == nil }.value
    XCTAssertTrue(off)
  }
}

final class V2AccessibilityRulesTests: XCTestCase {
  func testLargeTextRemovesTheLineLimit() {
    XCTAssertNil(AccessibilityRules.lineLimit(normal: 2, accessibility: true))
    XCTAssertEqual(AccessibilityRules.lineLimit(normal: 2, accessibility: false), 2)
    XCTAssertNil(AccessibilityRules.lineLimit(normal: 3, accessibility: true))
    XCTAssertEqual(AccessibilityRules.lineLimit(normal: 3, accessibility: false), 3)
  }

  func testTheHeroNameHasACeilingOnlyAtAccessibilitySizes() {
    XCTAssertEqual(AccessibilityRules.heroSize(scaled: 150, accessibility: true), 96)
    XCTAssertEqual(AccessibilityRules.heroSize(scaled: 150, accessibility: false), 150)
  }

  func testTheCeilingIsNotAFloor() {
    XCTAssertEqual(AccessibilityRules.heroSize(scaled: 68, accessibility: true), 68)
  }

  func testTheFirstValueIsAnnounced() {
    var gate = AnnouncementGate()
    XCTAssertTrue(gate.shouldAnnounce("5 lugares"))
  }

  func testTheSameValueIsNotRepeated() {
    var gate = AnnouncementGate()
    _ = gate.shouldAnnounce("5 lugares")
    XCTAssertFalse(gate.shouldAnnounce("5 lugares"))
  }

  func testANewValueIsAnnounced() {
    var gate = AnnouncementGate()
    _ = gate.shouldAnnounce("5 lugares")
    XCTAssertTrue(gate.shouldAnnounce("4 lugares"))
  }

  func testAnErrorThatAppearsAgainIsAnnouncedAgain() {
    var gate = AnnouncementGate()
    XCTAssertTrue(gate.shouldAnnounce("Não deu para salvar."))
    XCTAssertFalse(gate.shouldAnnounce(nil))
    XCTAssertTrue(gate.shouldAnnounce("Não deu para salvar."))
  }

  func testEmptyTextIsNeverAnnounced() {
    var gate = AnnouncementGate()
    XCTAssertFalse(gate.shouldAnnounce(""))
    XCTAssertFalse(gate.shouldAnnounce(nil))
  }

  func testTheResultAnnouncementNamesThePlace() {
    XCTAssertEqual(ResultAnnouncement.text(name: "Casa A"), "Sorteado: Casa A")
  }

  func testCallableOffTheMainActor() async {
    let text = await Task.detached { () -> String in
      var gate = AnnouncementGate()
      let first = gate.shouldAnnounce("x")
      return "\(AccessibilityRules.lineLimit(normal: 2, accessibility: true) as Int?)"
        + "\(AccessibilityRules.heroSize(scaled: 200, accessibility: true))"
        + "\(first)" + ResultAnnouncement.text(name: "A")
    }.value
    XCTAssertEqual(text, "nil96.0trueSorteado: A")
  }
}
