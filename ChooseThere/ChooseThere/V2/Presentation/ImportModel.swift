//
//  ImportModel.swift
//  ChooseThere V2
//
//  The import flow: choose a file, see what it holds, choose replace or merge (BR24.6,
//  BR24.7, BR24.9, BR24.11).
//

import Foundation
import Observation
import OSLog

/// Reads, decodes, validates and converts a file. Runs off the main actor.
nonisolated protocol BackupLoading: Sendable {
  func load(_ url: URL, localPlaces: [SavedPlace]) -> Result<ImportPlan, ImportError>
}

nonisolated struct BackupFileLoader: BackupLoading {
  func load(_ url: URL, localPlaces: [SavedPlace]) -> Result<ImportPlan, ImportError> {
    let data: Data
    do {
      data = try BackupFileReader.read(URLBackupSource(url: url))
    } catch {
      return .failure(error)
    }
    let content: BackupContent
    switch BackupFileCodec.decode(data) {
    case .success(let decoded): content = decoded
    case .failure(let error): return .failure(error)
    }
    if let refused = BackupValidator.validate(content, byteCount: data.count) {
      return .failure(refused)
    }
    switch content {
    case .current(let document):
      return .success(
        ImportPlan(
          source: .v2, placeCount: document.restaurants.count, visitCount: document.visits.count,
          hasPendingBora: document.pendingBora != nil, removedPlaceVisits: 0, document: document))
    case .legacy(let legacy):
      let converted = LegacyConverter.convert(legacy, localPlaces: localPlaces)
      let document = converted.document
      return .success(
        ImportPlan(
          source: .v1, placeCount: document.restaurants.count, visitCount: document.visits.count,
          hasPendingBora: document.pendingBora != nil,
          removedPlaceVisits: converted.removedPlaceVisits, document: document,
          replaceDocument: converted.replaceDocument,
          removedPlaceVisitsOnReplace: converted.removedPlaceVisitsOnReplace))
    }
  }
}

@MainActor
@Observable
final class ImportModel {
  enum State: Equatable {
    case idle
    case validating
    case ready(ImportPlan)
    case confirmingReplace(ImportPlan)
    case importing
    case done(ImportOutcome)
    case failed(ImportError)
    case interrupted(ImportPlan, ImportMode)
  }

  private(set) var state = State.idle
  /// Called after an import that wrote, so the screens read their data again.
  @ObservationIgnored var onImported: (() -> Void)?

  @ObservationIgnored private let loader: any BackupLoading
  @ObservationIgnored private let places: any PlacesProviding
  @ObservationIgnored private let executing: any BackupImportExecuting

  init(
    loader: any BackupLoading, places: any PlacesProviding, executing: any BackupImportExecuting
  ) {
    self.loader = loader
    self.places = places
    self.executing = executing
  }

  var isBusy: Bool { state == .validating || state == .importing }

  func start(url: URL) async {
    guard !isBusy else { return }
    state = .validating
    let local: [SavedPlace]
    do {
      local = try places.all()
    } catch {
      AppLog.data.error("import.start local places unreadable")
      state = .failed(.localDataUnreadable)
      return
    }
    let loader = self.loader
    let result = await Task.detached { loader.load(url, localPlaces: local) }.value
    switch result {
    case .success(let plan): state = .ready(plan)
    case .failure(let error): state = .failed(error)
    }
  }

  func chooseReplace() {
    guard case .ready(let plan) = state else { return }
    state = .confirmingReplace(plan)
  }

  func cancelReplace() {
    guard case .confirmingReplace(let plan) = state else { return }
    state = .ready(plan)
  }

  func confirmReplace() async {
    guard case .confirmingReplace(let plan) = state else { return }
    await execute(plan, .replace)
  }

  func merge() async {
    guard case .ready(let plan) = state else { return }
    await execute(plan, .merge)
  }

  func retry() async {
    guard case .interrupted(let plan, let mode) = state else { return }
    await execute(plan, mode)
  }

  /// Nothing was written.
  func cancel() {
    guard !isBusy else { return }
    state = .idle
  }

  func reset() {
    guard !isBusy else { return }
    state = .idle
  }

  private func execute(_ plan: ImportPlan, _ mode: ImportMode) async {
    state = .importing
    let outcome = await executing.execute(plan: plan, mode: mode)
    switch outcome.kind {
    case .done:
      state = .done(outcome)
      onImported?()
    case .interrupted:
      state = .interrupted(plan, mode)
    case .invalidFile:
      state = .failed(.invalidFile)
    case .unsupportedVersion:
      state = .failed(.unsupportedVersion)
    }
  }

  // MARK: Texts

  var summary: String {
    guard case .ready(let plan) = state else { return "" }
    return Self.summary(of: plan)
  }

  static func summary(of plan: ImportPlan) -> String {
    let places = CountText.places(plan.placeCount)
    let visits = CountText.visits(plan.visitCount)
    return plan.hasPendingBora ? "\(places), \(visits) e um Bora pendente" : "\(places) e \(visits)"
  }

  var message: String {
    switch state {
    case .idle: ""
    case .validating: "Lendo o arquivo…"
    case .ready(let plan): "O arquivo tem \(Self.summary(of: plan))."
    case .confirmingReplace: "Substituir apaga o que há aqui e coloca o conteúdo do arquivo."
    case .importing: "Importando…"
    case .done(let outcome): outcome.message
    case .failed(let error): error.message
    case .interrupted: ImportOutcome.interrupted.message
    }
  }

  var detail: String? {
    guard case .done(let outcome) = state, outcome.removedPlaceVisits > 0 else { return nil }
    let count = outcome.removedPlaceVisits
    return count == 1
      ? "1 visita é de um lugar que não está mais na lista e aparece como Lugar removido."
      : "\(CountText.visits(count)) são de lugares que não estão mais na lista e aparecem como Lugar removido."
  }

  var symbol: String {
    switch state {
    case .idle, .validating, .importing: "arrow.triangle.2.circlepath"
    case .ready, .confirmingReplace: "doc.text"
    case .done(let outcome): outcome.symbol
    case .failed(let error): error.symbol
    case .interrupted: ImportOutcome.interrupted.symbol
    }
  }
}
