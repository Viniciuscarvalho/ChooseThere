//
//  V2StoreListingTests.swift
//  ChooseThereTests
//
//  The store text kept in the repository: limits, wording and promises (BR25.15, BR25.18,
//  NFR1.37, NFR1.38, NFR9.54, NFR9.60).
//

import XCTest

@testable import ChooseThere

final class V2StoreListingTests: XCTestCase {
  private static let sections = [
    "Nome", "Subtítulo", "Texto promocional", "Palavras-chave", "Descrição",
    "Novidades da versão", "Nota para a revisão", "Legendas das capturas",
  ]

  private func document(_ name: String) throws -> String {
    let url = V2StoreDocs.folder().appendingPathComponent(name)
    guard FileManager.default.fileExists(atPath: url.path) else {
      throw NSError(
        domain: "V2StoreListingTests", code: 1,
        userInfo: [NSLocalizedDescriptionKey: "missing file: \(url.path)"])
    }
    return try String(contentsOf: url, encoding: .utf8)
  }

  private func metadata() throws -> String { try document("escolhe-ai-v2-metadata.pt-BR.md") }

  /// The text under `## <title>` up to the next `## ` heading, trimmed.
  private func section(_ title: String, in text: String) -> String? {
    let lines = text.components(separatedBy: "\n")
    guard let start = lines.firstIndex(of: "## \(title)") else { return nil }
    var body: [String] = []
    for line in lines[(start + 1)...] {
      if line.hasPrefix("## ") { break }
      body.append(line)
    }
    return body.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private func field(_ title: String) throws -> String {
    try XCTUnwrap(section(title, in: try metadata()), "missing section \(title)")
  }

  func testEveryFixedSectionExists() throws {
    let text = try metadata()
    for title in Self.sections {
      XCTAssertNotNil(section(title, in: text), "missing section \(title)")
    }
  }

  func testTheLimitsOfTheStoreAreRespected() throws {
    XCTAssertEqual(try field("Nome"), "Escolhe Aí")
    XCTAssertLessThanOrEqual(try field("Nome").count, 30)
    XCTAssertLessThanOrEqual(try field("Subtítulo").count, 30)
    XCTAssertLessThanOrEqual(try field("Texto promocional").count, 170)
    let keywords = try field("Palavras-chave")
    XCTAssertLessThanOrEqual(keywords.count, 100)
    XCTAssertFalse(keywords.contains(", "))
    XCTAssertFalse(keywords.contains(" ,"))
    let words = keywords.lowercased().split(separator: ",").map(String.init)
    for forbidden in ["escolhe", "aí", "sorteie", "onde", "comer", "sem", "drama"] {
      XCTAssertFalse(words.contains(forbidden), "keyword repeats name or subtitle: \(forbidden)")
    }
    XCTAssertLessThanOrEqual(try field("Descrição").count, 4000)
    XCTAssertLessThanOrEqual(try field("Novidades da versão").count, 4000)
  }

  func testTheCodeNameIsInNoField() throws {
    let text = try metadata()
    XCTAssertFalse(text.contains("ChooseThere"))
    XCTAssertFalse(try field("Legendas das capturas").contains("ChooseThere"))
  }

  func testNoForbiddenPromiseAppearsWithoutItsNegation() throws {
    var text = try metadata().lowercased()
    for allowed in ["sem conta", "sem anúncios", "sem rastreamento", "não coletamos dados"] {
      text = text.replacingOccurrences(of: allowed, with: " ")
    }
    for word in [
      "rastre", "anúncio", "conta", "coletamos seus", "login", "cadastro", "melhor", "grátis",
    ] {
      XCTAssertFalse(text.contains(word), "forbidden wording: \(word)")
    }
  }

  func testThePrivacySentenceIsInTheDescription() throws {
    XCTAssertTrue(
      try field("Descrição").contains(
        "Sem conta, sem anúncios, sem rastreamento. Seus lugares e visitas ficam no seu iPhone. A localização serve só para calcular distância e tempo."
      ))
  }

  func testTheUpgradeWarningIsInTheDescriptionAndInTheReleaseNotes() throws {
    for title in ["Descrição", "Novidades da versão"] {
      let body = try field(title)
      for literal in [
        "começa vazia", "backup", "antes de atualizar", "Ajustes > Backup > Importar backup",
        "Substituir", "Mesclar",
      ] {
        XCTAssertTrue(body.contains(literal), "\(title) misses \(literal)")
      }
    }
  }

  func testTheWarningNamesWhatTheAppReallyShows() throws {
    let root = V2SourceTree.v2().appendingPathComponent("Presentation")
    let backup = try String(
      contentsOf: root.appendingPathComponent("BackupSection.swift"), encoding: .utf8)
    let importSheet = try String(
      contentsOf: root.appendingPathComponent("ImportSheet.swift"), encoding: .utf8)
    XCTAssertTrue(backup.contains("\"Importar backup\""))
    XCTAssertTrue(importSheet.contains("\"Substituir\""))
    XCTAssertTrue(importSheet.contains("\"Mesclar\""))
    let all = try V2SourceTree.sources(in: root).map(\.text).joined(separator: "\n")
    XCTAssertTrue(all.contains("\"Ajustes\""))
  }

  func testTheReviewNoteNamesTheTransportExceptionsAndTheAge() throws {
    let note = try field("Nota para a revisão")
    for literal in [
      "NSAllowsArbitraryLoadsInWebContent", "ifood.com.br", "tripadvisor.com",
      "tripadvisor.com.br", "4+",
    ] {
      XCTAssertTrue(note.contains(literal), "review note misses \(literal)")
    }
  }

  func testTheAccessibilitySectionNeedsTheVerificationToPass() throws {
    let description = try field("Descrição")
    let log = try document("verification-log.md")
    let matrix =
      section("Matriz de acessibilidade (BR25.10)", in: log) ?? ""
    let cells = matrix.components(separatedBy: "\n")
      .filter { $0.hasPrefix("|") && !$0.contains("---") && !$0.contains("Tela") }
      .flatMap { $0.split(separator: "|").dropFirst().map { $0.trimmingCharacters(in: .whitespaces) } }
    XCTAssertFalse(cells.isEmpty, "the matrix has no rows")
    let allPass = cells.allSatisfy { $0 == "pass" }
    if !allPass {
      XCTAssertFalse(
        description.contains("ACESSIBILIDADE"),
        "the description claims accessibility without the matrix in pass")
    }
  }

  func testNoEnglishWordIsInTheStoreText() throws {
    XCTAssertEqual(TextSweeper.englishWords(in: try metadata()), [])
  }

  func testTheLogHasTheOpenPolicyAndSupportLine() throws {
    let log = try document("verification-log.md")
    let privacy = try XCTUnwrap(section("Privacidade e revisão", in: log))
    XCTAssertTrue(privacy.contains("URLs de política e suporte"))
  }
}
