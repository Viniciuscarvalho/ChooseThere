//
//  V2TextSweeper.swift
//  ChooseThereTests
//
//  The text sweep of the launch unit as a pure function over source text (BR25.11,
//  BR25.13). It finds the literals a person can read and checks them against seven rules.
//  Not part of the app.
//

import Foundation

enum TextSweeper {
  struct Finding: Equatable, CustomStringConvertible {
    var file: String
    var line: Int
    var rule: String
    var literal: String

    var description: String { "\(file):\(line) [\(rule)] \(literal)" }
  }

  static let rules = [
    "english-word", "product-name", "brand-case", "plural-interpolation", "debug", "gender",
    "ask-rating",
  ]

  /// English interface words, whole words only. Words that are also Portuguese ("a", "me",
  /// "for", "backup") are left out on purpose.
  static let englishWords: Set<String> = [
    "the", "and", "with", "save", "cancel", "delete", "error", "loading", "settings", "search",
    "back", "done", "close", "retry", "please", "failed", "sorry", "your", "you", "here", "this",
    "that", "try", "again", "edit", "share", "add", "remove", "choose", "select", "continue",
    "skip", "next", "previous", "open", "name", "history", "today", "location", "permission",
    "enable", "disable", "loading…", "something", "went", "wrong", "not", "found",
  ]

  /// Phrases that stay as they are and are cut out before the words are checked.
  static let allowedPhrases = ["Look Around", "OK", "Bora"]

  private static let visibleCallers = [
    "Text(", "Button(", "Label(", "Toggle(", "navigationTitle(", "accessibilityLabel(",
    "accessibilityHint(", "alert(", "confirmationDialog(", "Section(", "TextField(", "Picker(",
    "Stepper(", "DatePicker(", "Link(", "ProgressView(", "ContentUnavailableView(",
    "Menu(", "ShareLink(", "accessibilityValue(", "NavigationLink(",
  ]

  private static let ignoredFragments = [
    "AppLog", "Logger(", "accessibilityIdentifier", "systemName", "forKey", "os_log",
    "subsystem", "#Predicate", "Image(", "UIImage(", "URL(string",
  ]

  private static let genderPattern = try! NSRegularExpression(
    pattern: "\\b(obrigad[oa]|bem-vind[oa]|cadastrad[oa]|convidad[oa])\\b",
    options: [.caseInsensitive])
  private static let pluralPattern = try! NSRegularExpression(
    pattern: "\\\\\\((?:[^()]|\\([^()]*\\))*\\)\\s+(lugares|visitas|minutos|dias)\\b")
  private static let literalPattern = try! NSRegularExpression(
    pattern: "\"((?:[^\"\\\\]|\\\\.)*)\"")

  private static let logPattern = try! NSRegularExpression(
    pattern: "AppLog\\.|\\b[lL]ogger\\b|\\.(debug|error|info|notice|fault|warning)\\(")

  /// Opening minus closing parentheses outside string literals.
  private static func parenBalance(_ code: String) -> Int {
    var balance = 0
    var inString = false
    var previous: Character = " "
    for character in code {
      if character == "\"" && previous != "\\" { inString.toggle() }
      if !inString {
        if character == "(" { balance += 1 }
        if character == ")" { balance -= 1 }
      }
      previous = character
    }
    return balance
  }

  static func scan(file: String, text: String) -> [Finding] {
    var findings: [Finding] = []
    var debugDepth = 0
    var inDebug = false
    var logBalance = 0
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
    for (index, line) in lines.enumerated() {
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      if trimmed.hasPrefix("#if") {
        if inDebug || trimmed == "#if DEBUG" {
          inDebug = true
          debugDepth += 1
        }
        continue
      }
      if trimmed == "#endif", inDebug {
        debugDepth -= 1
        if debugDepth == 0 { inDebug = false }
        continue
      }
      if inDebug || trimmed.hasPrefix("//") || trimmed.isEmpty { continue }
      let code = String(line)
      // A log call that goes over several lines: its arguments are for the developer.
      if logBalance > 0 {
        logBalance = max(0, logBalance + parenBalance(code))
        continue
      }
      if logPattern.firstMatch(in: code, range: NSRange(code.startIndex..., in: code)) != nil {
        logBalance = max(0, parenBalance(code))
      }
      let number = index + 1
      func add(_ rule: String, _ literal: String) {
        findings.append(Finding(file: file, line: number, rule: rule, literal: literal))
      }

      // Code rules, whatever the line is.
      if file != "CountText.swift" {
        for match in matches(pluralPattern, in: code) { add("plural-interpolation", match) }
      }
      for call in ["print(", "NSLog(", "dump("] where containsCall(call, in: code) {
        add("debug", call)
      }

      if ignoredFragments.contains(where: { code.contains($0) }) { continue }

      let literals = literalsIn(code).filter { containsLetter($0) }
      guard !literals.isEmpty else { continue }
      let visible = isVisible(trimmed, code: code)
      for literal in literals {
        if literal.contains("Escolhe aí") || literal.contains("Escolhe Ai") {
          add("brand-case", literal)
        }
        guard visible else { continue }
        if literal.contains("ChooseThere") { add("product-name", literal) }
        if !isIdentifierLike(literal), let word = englishWord(in: literal) {
          add("english-word", "\(word) in \(literal)")
        }
        for token in ["TODO", "FIXME", "Lorem"] where literal.contains(token) {
          add("debug", literal)
        }
        if !matches(genderPattern, in: literal).isEmpty { add("gender", literal) }
        let lower = literal.lowercased()
        for phrase in ["avalie", "avaliar o app", "dê uma nota ao app", "estrelas na loja"]
        where lower.contains(phrase) {
          add("ask-rating", literal)
        }
      }
    }
    return findings
  }

  /// The English words found in free text (a Markdown file of the store), by the same
  /// rule as the source sweep.
  static func englishWords(in text: String) -> [String] {
    var found: [String] = []
    for line in text.split(separator: "\n") {
      if let word = englishWord(in: String(line)) { found.append(word) }
    }
    return found
  }

  // MARK: - Pieces

  private static func isVisible(_ trimmed: String, code: String) -> Bool {
    if visibleCallers.contains(where: { code.contains($0) }) { return true }
    // A literal returned for a title or message: `return "…"`, a case arm, a bare line.
    if trimmed.hasPrefix("\"") || trimmed.hasPrefix("return \"") { return true }
    if trimmed.hasPrefix("case "), trimmed.contains(": \"") { return true }
    if trimmed.contains("? \"") && trimmed.contains(": \"") { return true }
    return false
  }

  private static func isIdentifierLike(_ literal: String) -> Bool {
    !literal.contains(" ") && literal.contains { ".-_/:".contains($0) }
  }

  private static func containsLetter(_ literal: String) -> Bool {
    literal.contains { $0.isLetter }
  }

  private static func containsCall(_ call: String, in code: String) -> Bool {
    guard let range = code.range(of: call) else { return false }
    guard range.lowerBound > code.startIndex else { return true }
    let before = code[code.index(before: range.lowerBound)]
    return !(before.isLetter || before.isNumber || before == "_" || before == ".")
  }

  static func englishWord(in text: String) -> String? {
    var cleaned = text
    for phrase in allowedPhrases { cleaned = cleaned.replacingOccurrences(of: phrase, with: " ") }
    // Interpolations are code, not words.
    cleaned = cleaned.replacingOccurrences(
      of: "\\\\\\((?:[^()]|\\([^()]*\\))*\\)", with: " ", options: .regularExpression)
    let words = cleaned.lowercased().split { !($0.isLetter || $0 == "…") }.map(String.init)
    return words.first { englishWords.contains($0) }
  }

  private static func literalsIn(_ code: String) -> [String] {
    matches(literalPattern, in: code, group: 1)
  }

  private static func matches(
    _ regex: NSRegularExpression, in text: String, group: Int = 0
  ) -> [String] {
    let range = NSRange(text.startIndex..., in: text)
    return regex.matches(in: text, range: range).compactMap { match in
      Range(match.range(at: group), in: text).map { String(text[$0]) }
    }
  }
}
