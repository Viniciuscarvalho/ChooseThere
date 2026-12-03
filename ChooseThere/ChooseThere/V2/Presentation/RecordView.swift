//
//  RecordView.swift
//  ChooseThere V2
//
//  "Como foi?": the visit form, with only the rating required (US3.1, BR5).
//

import PhotosUI
import SwiftUI

struct RecordView: View {
  @State private var model: RecordModel
  @State private var photoItem: PhotosPickerItem?
  @State private var confirmsClose = false
  @Environment(\.dismiss) private var dismiss
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  init(
    pending: PendingBora, visits: any VisitRecording,
    onSaved: (@MainActor (PlaceVisit) -> Void)? = nil
  ) {
    let model = RecordModel(pending: pending, visits: visits)
    model.onSaved = onSaved
    _model = State(initialValue: model)
  }

  init(
    editing visit: PlaceVisit, visits: any VisitRecording,
    onSaved: (@MainActor (PlaceVisit) -> Void)? = nil
  ) {
    let model = RecordModel(editing: visit, visits: visits)
    model.onSaved = onSaved
    _model = State(initialValue: model)
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
          Text("Como foi no \(model.place.name)?")
            .font(Theme.board)
            .tracking(Theme.nameTracking)
            .accessibilityAddTraits(.isHeader)
          stars
          question("Voltaria?") {
            choice("Sim", .yes, $model.wouldReturn, id: "return.yes")
            choice("Talvez", .maybe, $model.wouldReturn, id: "return.maybe")
            choice("Não", .no, $model.wouldReturn, id: "return.no")
          }
          question("Combinou com o que vocês queriam?") {
            choice("Sim", true, $model.matched, id: "matched.yes")
            choice("Não", false, $model.matched, id: "matched.no")
          }
          question("Etiquetas") {
            ForEach(VisitTag.allCases, id: \.self) { tag in
              mark(label(tag), selected: model.tags.contains(tag), id: "tag.\(tag.rawValue)") {
                model.tags.formSymmetricDifference([tag])
              }
            }
          }
          DatePicker("Dia", selection: $model.date, in: ...Date(), displayedComponents: .date)
            .accessibilityIdentifier("record.date")
          photo
          TextField("Comentário", text: $model.comment, axis: .vertical)
            .lineLimit(3...)
            .textFieldStyle(.roundedBorder)
            .accessibilityIdentifier("record.comment")
        }
        .foregroundStyle(Theme.textPrimary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Space.margin)
      }
      .scrollDismissesKeyboard(.interactively)
      .safeAreaInset(edge: .bottom) { saveBar }
      .background(Theme.background)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Fechar") {
            if model.hasData {
              confirmsClose = true
            } else {
              dismiss()
            }
          }
          .accessibilityIdentifier("record.close")
        }
      }
      .confirmationDialog(
        "Descartar o que você preencheu?", isPresented: $confirmsClose, titleVisibility: .visible
      ) {
        Button("Descartar", role: .destructive) { dismiss() }
        Button("Continuar preenchendo", role: .cancel) {}
      }
    }
    .onChange(of: photoItem) {
      guard let item = photoItem else { return }
      model.loadPhoto { try await item.loadTransferable(type: Data.self) }
    }
  }

  private var stars: some View {
    HStack(spacing: 0) {
      ForEach(1...5, id: \.self) { value in
        Button {
          model.rating = value
        } label: {
          Image(systemName: value <= model.rating ? "star.fill" : "star")
            .font(.title)
            .foregroundStyle(Theme.accent)
            .frame(maxWidth: .infinity, minHeight: Theme.target)
        }
        .buttonStyle(.plain)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Nota")
    .accessibilityValue(model.rating == 0 ? "sem nota" : "\(model.rating) de 5")
    .accessibilityAdjustableAction { direction in
      switch direction {
      case .increment: model.rating = min(5, model.rating + 1)
      case .decrement: model.rating = max(1, model.rating - 1)
      @unknown default: break
      }
    }
    .accessibilityIdentifier("record.rating")
  }

  private var photo: some View {
    VStack(alignment: .leading, spacing: Theme.Space.s) {
      PhotosPicker(
        model.photo == nil ? "Foto" : "Trocar foto", selection: $photoItem, matching: .images
      )
      .buttonStyle(TextActionStyle())
      .accessibilityIdentifier("record.photo")
      if model.isLoadingPhoto {
        ProgressView()
          .accessibilityLabel("Carregando a foto")
      } else if let data = model.photo, let image = UIImage(data: data) {
        Image(uiImage: image)
          .resizable()
          .scaledToFit()
          .frame(maxHeight: 200)
          .accessibilityLabel("Foto da visita")
      }
      // Also while loading, so a slow photo never holds the record.
      if model.photo != nil || model.isLoadingPhoto {
        Button("Remover foto") {
          photoItem = nil
          model.removePhoto()
        }
        .buttonStyle(TextActionStyle())
      }
    }
  }

  private var saveBar: some View {
    VStack(spacing: Theme.Space.s) {
      if let message = model.saveMessage {
        Text(message)
          .font(Theme.meta)
          .foregroundStyle(Theme.textSecondary)
          .multilineTextAlignment(.center)
          .announcing(model.error)
          .accessibilityIdentifier("record.message")
      }
      Button("Salvar") {
        if model.save() { dismiss() }
      }
      .buttonStyle(CapsuleActionStyle())
      .disabled(!model.canSave)
      .accessibilityIdentifier("record.save")
    }
    .padding(.horizontal, Theme.Space.margin)
    .padding(.vertical, Theme.Space.m)
    .background(Theme.background)
  }

  private func question(_ title: String, @ViewBuilder options: () -> some View) -> some View {
    let layout =
      dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s))
      : AnyLayout(FlowLayout(spacing: Theme.Space.m))
    return VStack(alignment: .leading, spacing: Theme.Space.s) {
      Text(title)
        .font(Theme.meta)
        .foregroundStyle(Theme.textSecondary)
        .accessibilityAddTraits(.isHeader)
      layout { options() }
    }
  }

  /// One answer of a question; tapping the chosen one clears it.
  private func choice<Value: Equatable>(
    _ title: String, _ value: Value, _ selection: Binding<Value?>, id: String
  ) -> some View {
    mark(title, selected: selection.wrappedValue == value, id: id) {
      selection.wrappedValue = selection.wrappedValue == value ? nil : value
    }
  }

  private func mark(_ title: String, selected: Bool, id: String, action: @escaping () -> Void)
    -> some View
  {
    Button(action: action) {
      Text(selected ? "✓ \(title)" : title)
        .underline(selected)
        .foregroundStyle(selected ? Theme.accent : Theme.textPrimary)
        .frame(minWidth: Theme.target, minHeight: Theme.target)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(title)
    .accessibilityAddTraits(selected ? .isSelected : [])
    .accessibilityIdentifier("record.\(id)")
  }

  private func label(_ tag: VisitTag) -> String { tag.title }
}
