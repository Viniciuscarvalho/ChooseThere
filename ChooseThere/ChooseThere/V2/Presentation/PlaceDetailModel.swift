//
//  PlaceDetailModel.swift
//  ChooseThere V2
//
//  State of a place's screen: its visits, the warning of the last one, the route in Maps,
//  "Quero ir", removal and the picture (BR20.1 to BR20.4, BR21.1, NFR2.17, NFR9.28).
//

import Observation
import OSLog

@MainActor
@Observable
final class PlaceDetailModel {
  private(set) var place: SavedPlace
  /// This place's visits, newest first.
  private(set) var timeline: [PlaceVisit] = []
  private(set) var timelineError: String?
  /// "demorou" or "decepcionante" on the latest visit (BR20.2).
  private(set) var warning: String?
  private(set) var imageData: Data?
  /// The photo of the latest visit (AC4.2.1); `nil` without a visit or a photo.
  private(set) var latestPhoto: Data?
  var alert: String?

  @ObservationIgnored private(set) var imageAttempts = 0
  @ObservationIgnored private var left = false
  @ObservationIgnored private var isOpeningRoute = false

  @ObservationIgnored private let visits: any VisitRecording
  @ObservationIgnored private let editing: any PlacesEditing
  @ObservationIgnored private let images: any ImageProviding
  @ObservationIgnored private let maps: any MapsOpening

  private static let mapsFailure =
    "O Mapas não abriu. Confira se o app Mapas está instalado e tente de novo."

  init(
    place: SavedPlace,
    visits: any VisitRecording,
    editing: any PlacesEditing,
    images: any ImageProviding,
    maps: any MapsOpening
  ) {
    self.place = place
    self.visits = visits
    self.editing = editing
    self.images = images
    self.maps = maps
  }

  /// The place was edited: show the new values.
  func update(_ place: SavedPlace) {
    self.place = place
  }

  var details: ResultDetails {
    ResultDetails(place: place, position: nil, travel: nil)
  }

  var links: [ResultLink] { details.links }
  var canOpenRoute: Bool { place.coordinate != nil }

  // MARK: - Visits

  func load() {
    do throws(DataStoreError) {
      timeline = try visits.visits(forRestaurant: place.id)
      warning = VisitAssessment.warningLine(timeline.first?.tags ?? [])
      timelineError = nil
    } catch {
      timeline = []
      warning = nil
      timelineError = "Não deu para ler as visitas deste lugar."
      AppLog.places.error("timeline read \(String(describing: error), privacy: .public)")
    }
  }

  /// The photo of the most recent visit, read on demand with that one visit; the timeline
  /// itself loads no photos (AC4.2.1, NFR5.9).
  func loadLatestPhoto() {
    latestPhoto = nil
    guard let latest = timeline.first else { return }
    do throws(DataStoreError) {
      latestPhoto = try visits.visit(id: latest.id)?.photo
    } catch {
      // Not an error to show: the detail works without the photo.
      AppLog.places.error("latest photo read \(String(describing: error), privacy: .public)")
    }
  }

  /// What stands in for the timeline when there is none; never for a failed read (BR20.2).
  var emptyTimelineMessage: String? {
    timelineError == nil && timeline.isEmpty ? "Você ainda não registrou visita aqui." : nil
  }

  /// A tap on a visit of the timeline opens it to edit, with its photo; without it the
  /// form does not open, so a save cannot erase the photo (BR20.2, BR7.2).
  func openVisit(id: String) -> PlaceVisit? {
    do throws(DataStoreError) {
      if let visit = try visits.visit(id: id) { return visit }
      AppLog.places.error("open visit unknown")
    } catch {
      AppLog.places.error("open visit \(String(describing: error), privacy: .public)")
    }
    alert = "Não deu para abrir essa visita."
    return nil
  }

  /// "Registrar visita" from here: the form for this place, without a "Bora" being saved
  /// (BR20.1).
  func recordTarget() -> PendingBora {
    PendingBora(
      id: "detail-\(place.id)", restaurantId: place.id, restaurantName: place.name,
      latitude: place.latitude, longitude: place.longitude, address: place.address,
      cuisine: place.cuisine, createdAt: Date())
  }

  // MARK: - Route (no Bora from here, BR20.3)

  func openRoute() async {
    guard canOpenRoute, !isOpeningRoute else { return }
    isOpeningRoute = true
    defer { isOpeningRoute = false }
    if await !maps.open(place.snapshot) {
      AppLog.places.error("maps did not open")  // no name, address or position
      alert = Self.mapsFailure
    }
  }

  // MARK: - Quero ir and removal

  func toggleWantToGo() {
    do throws(DataStoreError) {
      try editing.setWantToGo(id: place.id, !place.wantToGo)
      place.wantToGo.toggle()
    } catch {
      alert = "Não deu para marcar. Tente de novo."
    }
  }

  /// `true` when the place is gone; its visits stay (BR18.1).
  func remove() -> Bool {
    do throws(DataStoreError) {
      try editing.remove(id: place.id)
      return true
    } catch {
      alert = "Não deu para remover. Tente de novo."
      return false
    }
  }

  // MARK: - Picture (BR21.1)

  /// The stored picture, or one attempt per opening to make it. No picture means only
  /// the name; nothing here is an error to show.
  func loadImage() async {
    guard !left else { return }
    if let stored = await images.image(for: place.id) {
      if !left { imageData = stored }
      return
    }
    guard imageAttempts == 0, place.coordinate != nil else { return }
    imageAttempts = 1
    let generated = await images.generate(for: place.snapshot)
    guard !left, !Task.isCancelled else { return }
    imageData = generated
  }

  /// The screen came to the front: its picture may be loaded again.
  func enter() {
    left = false
  }

  /// The screen left: an answer that arrives later is dropped (NFR2.17). The view runs
  /// `loadImage` in its own `.task`, which ends when it leaves.
  func leave() {
    left = true
  }
}
