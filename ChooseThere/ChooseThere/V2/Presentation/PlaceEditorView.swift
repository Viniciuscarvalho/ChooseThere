//
//  PlaceEditorView.swift
//  ChooseThere V2
//
//  The sheet to add or edit a place by hand: only the name is required (BR17).
//

import SwiftUI

/// How the editor ended.
enum PlaceEditorResult {
  case cancelled
  case saved(SavedPlace)
  /// The person chose "Abrir o existente" over saving a similar place.
  case openExisting(SavedPlace)
}

struct PlaceEditorView: View {
  @State private var model: PlaceEditorModel
  @State private var announcesNoPosition = false
  @State private var savedPlace: SavedPlace?
  private let router: ReminderRouter?
  private let onFinish: (PlaceEditorResult) -> Void

  /// Sizes that keep a pasted text from filling the screen or the store (NFR1.22).
  private enum Limit {
    static let name = 120
    static let address = 200
    static let phone = 30
    static let link = 300
    static let instagram = 80
  }

  init(
    services: AppServices, editing place: SavedPlace?, router: ReminderRouter? = nil,
    onFinish: @escaping (PlaceEditorResult) -> Void
  ) {
    _model = State(
      initialValue: PlaceEditorModel(
        places: services.places, resolver: services.resolver, settings: services.settings,
        editing: place))
    self.router = router
    self.onFinish = onFinish
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          TextField("Nome", text: limited(\.name, Limit.name))
            .accessibilityIdentifier("editor.name")
          if model.issues.contains(.nameMissing) {
            Text("Dê um nome ao lugar para salvar.")
              .font(Theme.meta)
              .foregroundStyle(Theme.textSecondary)
              .accessibilityIdentifier("editor.nameHint")
          }
          Picker("Cozinha", selection: cuisine) {
            ForEach(Cuisine.allCases.sorted { $0.sortOrder < $1.sortOrder }) { cuisine in
              Text(cuisine.displayName).tag(cuisine)
            }
          }
          .accessibilityIdentifier("editor.cuisine")
        }
        Section("Contato") {
          TextField("Endereço", text: limited(\.address, Limit.address), axis: .vertical)
            .textContentType(.fullStreetAddress)
            .accessibilityIdentifier("editor.address")
          TextField("Telefone", text: limited(\.phone, Limit.phone))
            .keyboardType(.phonePad)
            .textContentType(.telephoneNumber)
            .accessibilityIdentifier("editor.phone")
        }
        Section {
          ForEach(model.draft.links.indices, id: \.self) { index in
            TextField("Site", text: link(at: index))
              .keyboardType(.URL)
              .textInputAutocapitalization(.never)
              .autocorrectionDisabled()
              .accessibilityIdentifier("editor.link.\(index)")
          }
          Button("Adicionar um link") { model.draft.links.append("") }
            .accessibilityIdentifier("editor.addLink")
          if model.issues.contains(.linkInvalid) {
            Text("Use um link que comece com https://")
              .font(Theme.meta)
              .foregroundStyle(Theme.textSecondary)
              .accessibilityIdentifier("editor.linkHint")
          }
        } header: {
          Text("Links")
        }
        Section {
          TextField("Instagram", text: limited(\.instagram, Limit.instagram))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .accessibilityIdentifier("editor.instagram")
          if model.issues.contains(.instagramInvalid) {
            Text("Use @usuario, usuario ou o link do perfil.")
              .font(Theme.meta)
              .foregroundStyle(Theme.textSecondary)
              .accessibilityIdentifier("editor.instagramHint")
          }
        }
        if let error = model.error {
          Section {
            Text(error)
              .foregroundStyle(Theme.textPrimary)
              .accessibilityIdentifier("editor.error")
          }
        }
      }
      .scrollContentBackground(.hidden)
      .background(Theme.background)
      .navigationTitle(model.isEditing ? "Editar lugar" : "Novo lugar")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancelar") { onFinish(.cancelled) }
            .disabled(model.isSaving)
            .accessibilityIdentifier("editor.cancel")
        }
        ToolbarItem(placement: .confirmationAction) {
          Button(model.isSaving ? "Salvando…" : "Salvar") {
            Task { await model.save() }
          }
          .disabled(!model.canSave)
          .accessibilityIdentifier("editor.save")
        }
      }
    }
    .interactiveDismissDisabled(model.isSaving)
    .onAppear { router?.isFormOpen = true }
    .onDisappear { router?.isFormOpen = false }
    .onChange(of: model.outcome) {
      guard case .saved(let place, let withoutPosition)? = model.outcome else { return }
      if withoutPosition {
        savedPlace = place
        announcesNoPosition = true
      } else {
        onFinish(.saved(place))
      }
    }
    .onChange(of: model.existing) {
      if let existing = model.existing { onFinish(.openExisting(existing)) }
    }
    .alert(
      "Já existe um lugar parecido",
      isPresented: Binding(
        get: { model.duplicate != nil }, set: { if !$0 { model.dismissDuplicate() } })
    ) {
      Button("Abrir o existente") { model.openExisting() }
      Button("Salvar mesmo assim") { Task { await model.saveAnyway() } }
      Button("Cancelar", role: .cancel) {}
    } message: {
      Text(verbatim: model.duplicate?.name ?? "")
    }
    .alert("Lugar salvo sem localização", isPresented: $announcesNoPosition) {
      Button("OK") {
        if let savedPlace { onFinish(.saved(savedPlace)) }
      }
    } message: {
      Text(
        "Não achamos o endereço no mapa. O lugar entra no sorteio com qualquer distância. Para tentar de novo, edite o endereço."
      )
    }
  }

  // MARK: - Bindings

  private func limited(_ keyPath: WritableKeyPath<PlaceDraft, String>, _ limit: Int)
    -> Binding<String>
  {
    Binding(
      get: { model.draft[keyPath: keyPath] },
      set: { model.draft[keyPath: keyPath] = String($0.prefix(limit)) })
  }

  private func link(at index: Int) -> Binding<String> {
    Binding(
      get: { index < model.draft.links.count ? model.draft.links[index] : "" },
      set: {
        if index < model.draft.links.count { model.draft.links[index] = String($0.prefix(Limit.link)) }
      })
  }

  private var cuisine: Binding<Cuisine> {
    Binding(get: { model.draft.resolvedCuisine }, set: { model.draft.cuisine = $0 })
  }
}
