//
//  MapsOpener.swift
//  ChooseThere V2
//
//  Opens a route to a place in Apple Maps and says whether it opened (BR4.1).
//

import UIKit

@MainActor
final class MapsOpener: MapsOpening {
  private let openURL: (URL) async -> Bool

  init(openURL: @escaping (URL) async -> Bool = { await UIApplication.shared.open($0) }) {
    self.openURL = openURL
  }

  func open(_ place: PlaceSnapshot) async -> Bool {
    guard let url = Self.url(for: place) else { return false }
    return await openURL(url)
  }

  private static func url(for place: PlaceSnapshot) -> URL? {
    let destination: String
    if let coordinate = place.coordinate {
      destination = "\(coordinate.latitude),\(coordinate.longitude)"
    } else {
      destination = [place.name, place.address].compactMap(\.self).joined(separator: ", ")
    }
    var components = URLComponents()
    components.scheme = "maps"
    components.host = ""
    components.queryItems = [URLQueryItem(name: "daddr", value: destination)]
    return components.url
  }
}
