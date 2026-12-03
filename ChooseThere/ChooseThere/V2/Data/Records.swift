//
//  Records.swift
//  ChooseThere V2
//
//  SwiftData rows of the v2 store. Enumerations are stored as their raw strings;
//  an unknown value reads back as the default.
//

import Foundation
import SwiftData

@Model
final class PlaceRecord {
  @Attribute(.unique) var id: String
  var name: String
  var cuisine: String
  var category: String?
  var tags: [String]
  var address: String?
  var neighborhood: String?
  var city: String
  var latitude: Double?
  var longitude: Double?
  var links: [String]
  var phone: String?
  var instagram: String?
  var wantToGo: Bool
  var origin: String
  var archived: Bool

  init(_ place: SavedPlace) {
    id = place.id
    name = place.name
    cuisine = place.cuisine.rawValue
    category = place.category
    tags = place.tags
    address = place.address
    neighborhood = place.neighborhood
    city = place.city
    latitude = place.latitude
    longitude = place.longitude
    links = place.links
    phone = place.phone
    instagram = place.instagram
    wantToGo = place.wantToGo
    origin = place.origin.rawValue
    archived = place.archived
  }

  func update(from place: SavedPlace) {
    name = place.name
    cuisine = place.cuisine.rawValue
    category = place.category
    tags = place.tags
    address = place.address
    neighborhood = place.neighborhood
    city = place.city
    latitude = place.latitude
    longitude = place.longitude
    links = place.links
    phone = place.phone
    instagram = place.instagram
    wantToGo = place.wantToGo
    origin = place.origin.rawValue
    archived = place.archived
  }

  var value: SavedPlace {
    SavedPlace(
      id: id, name: name, cuisine: Cuisine(rawValue: cuisine) ?? .outros, category: category,
      tags: tags, address: address, neighborhood: neighborhood, city: city, latitude: latitude,
      longitude: longitude, links: links, phone: phone, instagram: instagram, wantToGo: wantToGo,
      origin: PlaceOrigin(rawValue: origin) ?? .catalog, archived: archived)
  }
}

@Model
final class VisitRecord {
  @Attribute(.unique) var id: String
  var restaurantId: String
  var restaurantName: String
  var latitude: Double?
  var longitude: Double?
  var cuisine: String
  var tagsOfPlace: [String]
  var date: Date
  var recordedAt: Date
  var rating: Int
  var wouldReturn: String?
  var matched: Bool?
  var tags: [String]
  var comment: String?
  @Attribute(.externalStorage) var photo: Data?

  init(_ visit: PlaceVisit) {
    id = visit.id
    restaurantId = visit.restaurantId
    restaurantName = visit.restaurantName
    latitude = visit.latitude
    longitude = visit.longitude
    cuisine = visit.cuisine.rawValue
    tagsOfPlace = visit.tagsOfPlace
    date = visit.date
    recordedAt = visit.recordedAt
    rating = visit.rating
    wouldReturn = visit.wouldReturn?.rawValue
    matched = visit.matched
    tags = visit.tags.map(\.rawValue).sorted()
    comment = visit.comment
    photo = visit.photo
  }

  /// Only what the person can edit; the identity, the place and `recordedAt` stay (BR7.1).
  func update(from visit: PlaceVisit) {
    date = visit.date
    rating = visit.rating
    wouldReturn = visit.wouldReturn?.rawValue
    matched = visit.matched
    tags = visit.tags.map(\.rawValue).sorted()
    comment = visit.comment
    photo = visit.photo
  }

  /// Without `includingPhoto` the externally stored photo is not read at all.
  func value(includingPhoto: Bool) -> PlaceVisit {
    PlaceVisit(
      id: id, restaurantId: restaurantId, restaurantName: restaurantName, latitude: latitude,
      longitude: longitude, cuisine: Cuisine(rawValue: cuisine) ?? .outros, tagsOfPlace: tagsOfPlace,
      date: date, recordedAt: recordedAt, rating: rating,
      wouldReturn: wouldReturn.flatMap(WouldReturn.init(rawValue:)), matched: matched,
      tags: Set(tags.compactMap(VisitTag.init(rawValue:))), comment: comment,
      photo: includingPhoto ? photo : nil)
  }
}

@Model
final class PendingBoraRecord {
  @Attribute(.unique) var id: String
  var restaurantId: String?
  var restaurantName: String
  var latitude: Double?
  var longitude: Double?
  var address: String?
  var cuisine: String
  var createdAt: Date

  init(_ pending: PendingBora) {
    id = pending.id
    restaurantId = pending.restaurantId
    restaurantName = pending.restaurantName
    latitude = pending.latitude
    longitude = pending.longitude
    address = pending.address
    cuisine = pending.cuisine.rawValue
    createdAt = pending.createdAt
  }

  var value: PendingBora {
    PendingBora(
      id: id, restaurantId: restaurantId, restaurantName: restaurantName, latitude: latitude,
      longitude: longitude, address: address, cuisine: Cuisine(rawValue: cuisine) ?? .outros,
      createdAt: createdAt)
  }
}
