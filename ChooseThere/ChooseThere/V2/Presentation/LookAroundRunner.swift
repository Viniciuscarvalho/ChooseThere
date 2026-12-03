//
//  LookAroundRunner.swift
//  ChooseThere V2
//
//  "Buscar imagens agora": Look Around for the places that have no image, ten at a time,
//  stopping between batches when asked (BR24.14, NFR2.23).
//

import Foundation
import Observation

@MainActor
@Observable
final class LookAroundRunner {
  enum State: Equatable {
    case idle
    case running(received: Int, failed: Int, total: Int)
    case finished(received: Int, failed: Int, total: Int)
    case cancelled(received: Int, failed: Int, total: Int)
  }

  static let batchSize = 10

  private(set) var state = State.idle
  /// The size of each batch that started, in order.
  private(set) var batchSizes: [Int] = []
  private var readFailed = false
  private var cancelRequested = false
  @ObservationIgnored private var task: Task<Void, Never>?

  @ObservationIgnored private let places: any PlacesProviding
  @ObservationIgnored private let images: any ImageProviding

  init(places: any PlacesProviding, images: any ImageProviding) {
    self.places = places
    self.images = images
  }

  var isRunning: Bool {
    if case .running = state { return true }
    return false
  }

  func start() {
    guard !isRunning else { return }
    task = Task { await run() }
  }

  /// Stops after the batch in progress; the ones already finished stay.
  func cancel() {
    cancelRequested = true
    task?.cancel()
  }

  func run() async {
    guard !isRunning else { return }
    cancelRequested = false
    readFailed = false
    batchSizes = []

    let missing = await placesWithoutImage()
    let total = missing.count
    var received = 0
    var failed = 0
    state = total == 0 ? .finished(received: 0, failed: 0, total: 0) : .running(received: 0, failed: 0, total: total)
    guard total > 0 else { return }

    let images = self.images
    for start in stride(from: 0, to: total, by: Self.batchSize) {
      if cancelRequested || Task.isCancelled {
        state = .cancelled(received: received, failed: failed, total: total)
        return
      }
      let batch = Array(missing[start..<min(start + Self.batchSize, total)])
      batchSizes.append(batch.count)
      let results = await withTaskGroup(of: Bool.self) { group in
        for place in batch {
          group.addTask { await images.generate(for: place.snapshot) != nil }
        }
        var found = 0
        for await ok in group where ok { found += 1 }
        return found
      }
      received += results
      failed += batch.count - results
      state = .running(received: received, failed: failed, total: total)
    }
    state = .finished(received: received, failed: failed, total: total)
  }

  private func placesWithoutImage() async -> [SavedPlace] {
    let all: [SavedPlace]
    do throws(DataStoreError) {
      all = try places.all()
    } catch {
      readFailed = true
      return []
    }
    var missing: [SavedPlace] = []
    for place in all where await images.image(for: place.id) == nil {
      missing.append(place)
    }
    return missing
  }

  // MARK: Texts

  /// "N de M", read out as it advances.
  var progressLine: String? {
    switch state {
    case .idle: nil
    case .running(let received, let failed, let total),
      .finished(let received, let failed, let total),
      .cancelled(let received, let failed, let total):
      "\(received + failed) de \(total)"
    }
  }

  var message: String? {
    switch state {
    case .idle, .running:
      nil
    case .finished(let received, let failed, let total):
      if readFailed { "Não deu para ler seus lugares. Tente de novo." }
      else if total == 0 { "Todos os lugares já têm imagem." }
      else { Self.counts(received: received, failed: failed) }
    case .cancelled(let received, let failed, _):
      "Parou. " + Self.counts(received: received, failed: failed)
    }
  }

  private static func counts(received: Int, failed: Int) -> String {
    failed == 0
      ? "\(received) imagens novas."
      : "\(received) imagens novas. \(failed) sem imagem disponível."
  }
}
