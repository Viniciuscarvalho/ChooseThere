//
//  ResultExtrasViews.swift
//  ChooseThere V2
//
//  The links of a result and "Os que saíram" (BR13.1, BR14.3).
//

import SwiftUI

/// Only the links that are filled and safe; opening one sends nothing (BR13.1).
struct LinksRow: View {
  let links: [ResultLink]
  /// On the accent background of a result; on the plain background of a place's screen
  /// the accent itself.
  var color = Theme.onAccent
  @Environment(\.openURL) private var openURL

  var body: some View {
    if !links.isEmpty {
      FlowLayout(spacing: Theme.Space.m) {
        ForEach(Array(links.enumerated()), id: \.offset) { _, link in
          Button(link.title) { openURL(link.url) }
            .buttonStyle(TextActionStyle(color: color))
            .accessibilityIdentifier("result.link.\(link.kind.identifier)")
        }
      }
    }
  }
}

extension ResultLink.Kind {
  fileprivate var identifier: String {
    switch self {
    case .site: "site"
    case .phone: "phone"
    case .instagram: "instagram"
    }
  }
}

/// The last places that came out in this round, newest first, to go back to one.
struct LeftOutView: View {
  let model: ResultModel

  var body: some View {
    let places = model.leftOut
    if !places.isEmpty {
      VStack(alignment: .leading, spacing: Theme.Space.xs) {
        Text("Os que saíram")
          .font(Theme.meta)
          .accessibilityAddTraits(.isHeader)
        ForEach(places) { place in
          Button {
            Task { await model.chooseLeftOut(place) }
          } label: {
            Text(verbatim: place.name)
              .frame(maxWidth: .infinity, minHeight: Theme.target, alignment: .leading)
              .contentShape(Rectangle())
          }
          .buttonStyle(TextActionStyle(color: Theme.onAccent))
          .accessibilityLabel("Voltar para \(place.name)")
          .accessibilityIdentifier("result.leftOut.\(place.id)")
        }
      }
      .accessibilityIdentifier("result.leftOut")
    }
  }
}
