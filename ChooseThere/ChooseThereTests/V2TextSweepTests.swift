//
//  V2TextSweepTests.swift
//  ChooseThereTests
//
//  The text sweep: seven rules over the v2 source, in pt-BR (BR25.11, BR25.13, F-11,
//  F-12, F-21).
//

import XCTest

@testable import ChooseThere

final class V2TextSweepTests: XCTestCase {
  private func rules(_ text: String, file: String = "Fixture.swift") -> [String] {
    TextSweeper.scan(file: file, text: text).map(\.rule)
  }

  // MARK: - The sweeper itself, one finding and one clean case per rule

  func testEnglishWordIsFoundInTheCallersOfVisibleText() {
    XCTAssertEqual(rules("Text(\"Save your place\")"), ["english-word"])
    XCTAssertEqual(rules("Button(\"Cancel\") { }"), ["english-word"])
    XCTAssertEqual(rules(".navigationTitle(\"Settings\")"), ["english-word"])
    XCTAssertEqual(rules(".accessibilityHint(\"tap to retry\")"), ["english-word"])
    XCTAssertEqual(rules("return \"Loading\""), ["english-word"])
  }

  func testEnglishWordIsNotFoundInPortugueseOrAllowedPhrases() {
    XCTAssertEqual(rules("Text(\"Salvar o lugar\")"), [])
    XCTAssertEqual(rules("Button(\"OK\", role: .cancel) { }"), [])
    XCTAssertEqual(rules("Button(\"Bora\") { }"), [])
    XCTAssertEqual(rules("Text(\"Look Around\")"), [])
    XCTAssertEqual(rules("Text(\"Importar backup\")"), [])
    XCTAssertEqual(rules("let kind = \"save\""), [])
  }

  func testProductNameIsFoundInAVisibleLiteralOnly() {
    XCTAssertEqual(rules("Text(\"Abra o ChooseThere\")"), ["product-name"])
    XCTAssertEqual(rules("static let subsystem = \"dev.com.ChooseThere\""), [])
    XCTAssertEqual(rules("// ChooseThere V2"), [])
    XCTAssertEqual(rules("Logger(subsystem: \"ChooseThere\", category: \"x\")"), [])
  }

  func testBrandCaseIsFoundInAnyLiteral() {
    XCTAssertEqual(rules("Text(\"Bem Escolhe aí\")"), ["brand-case"])
    XCTAssertEqual(rules("let name = \"Escolhe Ai\""), ["brand-case"])
    XCTAssertEqual(rules("Text(\"Escolhe Aí\")"), [])
  }

  func testPluralInterpolationIsFoundOutsideCountText() {
    XCTAssertEqual(rules("let a = \"\\(count) lugares\""), ["plural-interpolation"])
    XCTAssertEqual(rules("let a = \"\\(items.count) visitas\""), ["plural-interpolation"])
    XCTAssertEqual(rules("let a = \"\\(minutes(x)) minutos\""), ["plural-interpolation"])
    XCTAssertEqual(rules("let a = \"\\(n) dias\""), ["plural-interpolation"])
    XCTAssertEqual(rules("let a = CountText.places(count)"), [])
    XCTAssertEqual(rules("let a = \"\\(count) lugares\"", file: "CountText.swift"), [])
  }

  func testDebugLeftoversAreFoundOutsideDebugBlocks() {
    XCTAssertEqual(rules("print(\"x\")"), ["debug"])
    XCTAssertEqual(rules("NSLog(\"x\")"), ["debug"])
    XCTAssertEqual(rules("dump(value)"), ["debug"])
    XCTAssertEqual(rules("Text(\"TODO escrever\")"), ["debug"])
    XCTAssertEqual(rules("Text(\"Lorem ipsum\")"), ["debug"])
    XCTAssertEqual(rules("#if DEBUG\nprint(\"x\")\n#endif"), [])
    XCTAssertEqual(rules("let sprint(x) = 1"), [])
    XCTAssertEqual(rules("// print(\"x\")"), [])
  }

  func testGenderedWordsAreFound() {
    XCTAssertEqual(rules("Text(\"Bem-vindo ao app\")"), ["gender"])
    XCTAssertEqual(rules("Text(\"Obrigada!\")"), ["gender"])
    XCTAssertEqual(rules("Text(\"Convidado/a\")"), ["gender"])
    XCTAssertEqual(rules("Text(\"Bem-vindo(a)\")"), ["gender"])
    XCTAssertEqual(rules("Text(\"Que bom ter você aqui\")"), [])
  }

  func testAskingForARatingInTheAppIsFound() {
    XCTAssertEqual(rules("Text(\"Avalie o app\")"), ["ask-rating"])
    XCTAssertEqual(rules("Text(\"Dê uma nota ao app\")"), ["ask-rating"])
    XCTAssertEqual(rules("Text(\"Deixe estrelas na loja\")"), ["ask-rating"])
    XCTAssertEqual(rules("Text(\"Avalie como foi\")"), ["ask-rating"])
    XCTAssertEqual(rules("Text(\"Aprender com minhas avaliações\")"), [])
  }

  func testIgnoredLinesAndLiterals() {
    XCTAssertEqual(rules(".accessibilityIdentifier(\"settings.save\")"), [])
    XCTAssertEqual(rules("Image(systemName: \"gearshape\")"), [])
    XCTAssertEqual(rules("defaults.set(1, forKey: \"Cancel\")"), [])
    XCTAssertEqual(rules("AppLog.data.error(\"open failed\")"), [])
    XCTAssertEqual(rules("Text(\"123\")"), [])
    XCTAssertEqual(rules("Text(\"settings.title\")"), [])
  }

  func testAFindingNamesFileLineRuleAndLiteral() {
    let found = TextSweeper.scan(file: "A.swift", text: "let x = 1\nText(\"Cancel\")")
    XCTAssertEqual(found.first?.file, "A.swift")
    XCTAssertEqual(found.first?.line, 2)
    XCTAssertEqual(found.first?.rule, "english-word")
    XCTAssertTrue(found.first?.literal.contains("Cancel") ?? false)
  }

  // MARK: - The v2 source

  /// File, then rule, then the reason it is allowed. An entry nothing uses fails the test.
  private let exceptions: [String: [String: String]] = [
    // `operation` only names the step in a log line ("edit failed"), never reaches the screen.
    "RecordModel.swift": ["english-word": "operation name used only by AppLog"]
  ]

  func testTheV2SourceIsClean() throws {
    var used: Set<String> = []
    var failures: [String] = []
    for source in try V2SourceTree.sources(in: V2SourceTree.v2()) {
      for finding in TextSweeper.scan(file: source.name, text: source.text) {
        if exceptions[source.name]?[finding.rule] != nil {
          used.insert("\(source.name)/\(finding.rule)")
        } else {
          failures.append(finding.description)
        }
      }
    }
    XCTAssertEqual(failures, [], "text sweep findings")
    for (file, byRule) in exceptions {
      for rule in byRule.keys where !used.contains("\(file)/\(rule)") {
        XCTFail("exception \(file)/\(rule) is not used any more")
      }
    }
  }

  func testTheSweepFailsWhenTheFolderIsNotFound() {
    XCTAssertThrowsError(
      try V2SourceTree.sources(in: V2SourceTree.v2().appendingPathComponent("nowhere")))
  }

  // MARK: - The three findings fixed in code

  func testTheExportFolderUsesTheProductNameWithoutTheCodeName() {
    XCTAssertEqual(ExportStaging.folderName, "EscolheAiExport")
  }

  func testTheInvalidFileMessageUsesTheBrandSpelling() {
    XCTAssertTrue(ImportError.invalidFile.message.contains("Escolhe Aí"))
    XCTAssertFalse(ImportError.invalidFile.message.contains("Escolhe aí"))
  }

  @MainActor
  func testTheV1NoticeSaysWhatToDoWhenTheOldVersionIsGone() {
    let text = V1NoticeSheet.bodyText
    XCTAssertTrue(
      text.contains(
        "Se a versão anterior não está mais no aparelho, só um arquivo de backup que você já tenha feito traz esses dados."
      ))
    XCTAssertEqual(TextSweeper.scan(file: "V1NoticeSheet.swift", text: "Text(\"\(text)\")"), [])
  }
}
