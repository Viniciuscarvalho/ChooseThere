//
//  PlaceDetailView.swift
//  ChooseThere V2
//
//  A place's screen: its details, the route in Maps, "Quero ir" and its visits (BR20,
//  BR21). Without a picture it is only the name.
//

import MapKit
import SwiftUI
import UIKit

struct PlaceDetailView: View {
  /// The one visit form on screen: a new record for this place or an edit.
  private enum OpenForm: Identifiable {
    case record(PendingBora)
    case edit(PlaceVisit)

    var id: String {
      switch self {
      case .record(let pending): "record.\(pending.id)"
      case .edit(let visit): "edit.\(visit.id)"
      }
    }
  }

  @State private var model: PlaceDetailModel
  @State private var form: OpenForm?
  @State private var editing = false
  @State private var confirmsRemove = false
  private let services: AppServices
  private let router: ReminderRouter
  /// The place is gone: the list behind goes back to the top and reloads.
  private let onRemoved: () -> Void
  @Environment(\.dismiss) private var dismiss
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  init(
    services: AppServices, router: ReminderRouter, place: SavedPlace,
    onRemoved: @escaping () -> Void
  ) {
    self.services = services
    self.router = router
    self.onRemoved = onRemoved
    _model = State(
      initialValue: PlaceDetailModel(
        place: place, visits: services.visits, editing: services.editing,
        images: services.images, maps: services.maps))
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Theme.Space.l) {
        if let data = model.imageData, let image = UIImage(data: data) {
          Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(maxWidth: .infinity, minHeight: 180, maxHeight: 220)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius))
            .accessibilityHidden(true)
            .accessibilityIdentifier("detail.image")
        }
        header
        if let coordinate = model.place.coordinate {
          placeMap(coordinate)
        } else {
          missingPosition
        }
        actions
        if let warning = model.warning {
          Text(verbatim: warning)
            .font(Theme.meta)
            .foregroundStyle(Theme.textPrimary)
            .accessibilityIdentifier("detail.warning")
        }
        timeline
        Button("Remover", role: .destructive) { confirmsRemove = true }
          .buttonStyle(TextActionStyle(color: .red))
          .accessibilityIdentifier("detail.remove")
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(Theme.Space.margin)
    }
    .background(Theme.background)
    .navigationBarTitleDisplayMode(.inline)
    .task {
      model.enter()
      model.load()
      model.loadLatestPhoto()
      await model.loadImage()
    }
    .onDisappear { model.leave() }
    .fullScreenCover(item: $form, onDismiss: formClosed) { form in
      switch form {
      case .record(let pending):
        RecordView(
          pending: pending, visits: services.visits,
          onSaved: { services.review?.visitSaved($0) })
      case .edit(let visit):
        RecordView(
          editing: visit, visits: services.visits,
          onSaved: { services.review?.visitSaved($0) })
      }
    }
    .sheet(isPresented: $editing) {
      PlaceEditorView(services: services, editing: model.place, router: router) { result in
        editing = false
        if case .saved(let saved) = result {
          model.update(saved)
          model.load()
        }
      }
    }
    .confirmationDialog(
      "Remover este lugar?", isPresented: $confirmsRemove, titleVisibility: .visible
    ) {
      Button("Remover", role: .destructive) {
        if model.remove() {
          onRemoved()
          dismiss()
        }
      }
      Button("Cancelar", role: .cancel) {}
    } message: {
      Text("As visitas dele continuam em Visitas.")
    }
    .alert(
      "Algo não deu certo",
      isPresented: Binding(get: { model.alert != nil }, set: { if !$0 { model.alert = nil } })
    ) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(model.alert ?? "")
    }
  }

  // MARK: - Pieces

  private var header: some View {
    VStack(alignment: .leading, spacing: Theme.Space.xs) {
      Text(verbatim: model.place.name)
        .font(Theme.board)
        .tracking(Theme.nameTracking)
        .foregroundStyle(Theme.textPrimary)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("detail.name")
      Text(verbatim: subtitle)
        .font(Theme.meta)
        .foregroundStyle(Theme.textSecondary)
      if let address = model.place.address, !address.isEmpty {
        Text(verbatim: address)
          .foregroundStyle(Theme.textPrimary)
          .accessibilityIdentifier("detail.address")
      }
      LinksRow(links: model.links, color: Theme.accent)
    }
  }

  private var subtitle: String {
    var parts = [model.place.cuisine.displayName]
    if let neighborhood = model.place.neighborhood, !neighborhood.isEmpty {
      parts.append(neighborhood)
    }
    return parts.joined(separator: " · ")
  }

  private var missingPosition: some View {
    VStack(alignment: .leading, spacing: Theme.Space.xs) {
      Text("Sem localização")
        .font(Theme.meta)
        .foregroundStyle(Theme.textPrimary)
      Text("Sem a posição não dá para abrir a rota. Edite o endereço para tentar de novo.")
        .font(Theme.meta)
        .foregroundStyle(Theme.textSecondary)
    }
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("detail.noPosition")
  }

  /// Only where there is a real position: never a map on an invented one (BR20.4).
  private func placeMap(_ coordinate: Coordinate) -> some View {
    let center = CLLocationCoordinate2D(
      latitude: coordinate.latitude, longitude: coordinate.longitude)
    return Map(
      initialPosition: .region(
        MKCoordinateRegion(center: center, latitudinalMeters: 600, longitudinalMeters: 600)),
      interactionModes: []
    ) {
      Marker(model.place.name, coordinate: center)
    }
    .frame(height: 160)
    .clipShape(RoundedRectangle(cornerRadius: Theme.radius))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Mapa do lugar")
    .accessibilityIdentifier("detail.map")
  }

  private var actions: some View {
    VStack(alignment: .leading, spacing: Theme.Space.s) {
      Button("Rota") { Task { await model.openRoute() } }
        .buttonStyle(CapsuleActionStyle())
        .disabled(!model.canOpenRoute)
        .accessibilityHint(model.canOpenRoute ? "abre o Mapas" : "sem localização, edite o endereço")
        .accessibilityIdentifier("detail.route")
      Button("Registrar visita") { present(.record(model.recordTarget())) }
        .buttonStyle(TextActionStyle())
        .accessibilityIdentifier("detail.record")
      Button(model.place.wantToGo ? "✓ Na lista Quero ir" : "Quero ir") { model.toggleWantToGo() }
        .buttonStyle(TextActionStyle())
        .accessibilityLabel(model.place.wantToGo ? "Quero ir, marcado" : "Quero ir")
        .accessibilityHint(model.place.wantToGo ? "toque para desmarcar" : "toque para marcar")
        .accessibilityAddTraits(model.place.wantToGo ? .isSelected : [])
        .accessibilityIdentifier("detail.wantToGo")
      Button("Editar") { editing = true }
        .buttonStyle(TextActionStyle())
        .accessibilityIdentifier("detail.edit")
    }
  }

  private func present(_ next: OpenForm) {
    router.isFormOpen = true
    form = next
  }

  private func formClosed() {
    router.isFormOpen = false
    model.load()
    model.loadLatestPhoto()
  }

  private var timeline: some View {
    VStack(alignment: .leading, spacing: Theme.Space.m) {
      Text("Visitas")
        .font(Theme.meta)
        .foregroundStyle(Theme.textSecondary)
        .accessibilityAddTraits(.isHeader)
      if let error = model.timelineError {
        Text(error)
          .foregroundStyle(Theme.textPrimary)
          .accessibilityIdentifier("detail.timelineError")
      } else if let empty = model.emptyTimelineMessage {
        Text(empty)
          .foregroundStyle(Theme.textSecondary)
          .accessibilityIdentifier("detail.noVisits")
      }
      if let data = model.latestPhoto, let image = UIImage(data: data) {
        Image(uiImage: image)
          .resizable()
          .scaledToFit()
          .frame(maxHeight: 200)
          .clipShape(RoundedRectangle(cornerRadius: Theme.radius))
          .accessibilityLabel("Foto da última visita")
          .accessibilityIdentifier("detail.latestPhoto")
      }
      ForEach(model.timeline) { visit in
        visitRow(visit)
      }
    }
  }

  /// Date, rating, "Voltaria?" and tags; a tap opens the visit to edit (BR20.2).
  private func visitRow(_ visit: PlaceVisit) -> some View {
    let day = visit.date.formatted(
      .dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "pt_BR")))
    var summary = ["Nota \(visit.rating) de 5", day]
    if let wouldReturn = visit.wouldReturn { summary.append("Voltaria: \(wouldReturn.title)") }
    let tags = visit.tags.sorted { $0.rawValue < $1.rawValue }.map(\.title)
    return Button {
      if let loaded = model.openVisit(id: visit.id) { present(.edit(loaded)) }
    } label: {
      VStack(alignment: .leading, spacing: Theme.Space.xs) {
        Text(verbatim: summary.joined(separator: " · "))
          .font(Theme.meta)
          .foregroundStyle(Theme.textPrimary)
        if !tags.isEmpty {
          Text(verbatim: tags.joined(separator: " · "))
            .font(Theme.meta)
            .foregroundStyle(Theme.textSecondary)
        }
        if let comment = visit.comment, !comment.isEmpty {
          Text(verbatim: comment)
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(
              AccessibilityRules.lineLimit(
                normal: 3, accessibility: dynamicTypeSize.isAccessibilitySize)
            )
        }
      }
      .multilineTextAlignment(.leading)
      .frame(maxWidth: .infinity, alignment: .leading)
      .frame(minHeight: Theme.target)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityHint("toque para editar")
    .accessibilityIdentifier("detail.visit")
  }
}
