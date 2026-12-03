//
//  LinkRules.swift
//  ChooseThere V2
//
//  Which links of a result may be opened: only `https`, `tel` and the Instagram profile
//  (BR13.1). A link only opens its destination; nothing is sent.
//

import Foundation

nonisolated struct ResultLink: Equatable, Sendable {
  enum Kind: Equatable, Sendable {
    case site, phone, instagram
  }

  var kind: Kind
  var title: String
  var url: URL
}

nonisolated enum LinkRules {
  static func webURL(_ text: String) -> URL? {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !hasControlCharacters(text),
      let components = URLComponents(string: text), components.scheme?.lowercased() == "https",
      let host = components.host, !host.isEmpty, let url = components.url
    else { return nil }
    return url
  }

  /// Digits, with a leading `+` kept; at least eight digits.
  static func phoneURL(_ text: String) -> URL? {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    let body = text.lowercased().hasPrefix("tel:") ? String(text.dropFirst(4)) : text
    let allowed = Set("0123456789+ ()-.")
    guard !body.isEmpty, body.allSatisfy({ allowed.contains($0) }) else { return nil }
    let digits = body.filter(\.isNumber)
    guard digits.count >= 8 else { return nil }
    let number = (body.trimmingCharacters(in: .whitespaces).hasPrefix("+") ? "+" : "") + digits
    return URL(string: "tel:\(number)")
  }

  /// A handle (`@name` or `name`) or a profile link; always the same profile address.
  static func instagramURL(_ text: String) -> URL? {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    var handle = text
    if text.contains("/") || text.contains(":") {
      guard let components = URLComponents(string: text), components.scheme == "https",
        let host = components.host?.lowercased(), host == "instagram.com" || host == "www.instagram.com"
      else { return nil }
      let parts = components.path.split(separator: "/", omittingEmptySubsequences: true)
      guard parts.count == 1 else { return nil }
      handle = String(parts[0])
    }
    if handle.hasPrefix("@") { handle.removeFirst() }
    let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._")
    guard (1...30).contains(handle.count), handle.allSatisfy({ allowed.contains($0) }),
      handle != ".", handle != ".."
    else { return nil }
    return URL(string: "https://www.instagram.com/\(handle)")
  }

  /// What the person can open, in a fixed order; what is missing or unsafe is left out.
  static func links(of candidate: DrawCandidate) -> [ResultLink] {
    var links: [ResultLink] = []
    for text in candidate.links {
      if let url = webURL(text) {
        links.append(ResultLink(kind: .site, title: "Abrir o site", url: url))
      } else if text.lowercased().hasPrefix("tel:"), let url = phoneURL(text) {
        links.append(ResultLink(kind: .phone, title: "Ligar", url: url))
      }
    }
    if let phone = candidate.phone, let url = phoneURL(phone) {
      links.append(ResultLink(kind: .phone, title: "Ligar", url: url))
    }
    if let instagram = candidate.instagram, let url = instagramURL(instagram) {
      links.append(ResultLink(kind: .instagram, title: "Ver no Instagram", url: url))
    }
    return links
  }

  private static func hasControlCharacters(_ text: String) -> Bool {
    text.unicodeScalars.contains { $0.properties.generalCategory == .control }
  }
}
