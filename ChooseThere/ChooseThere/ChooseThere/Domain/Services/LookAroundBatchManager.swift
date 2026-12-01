//
//  LookAroundBatchManager.swift
//  ChooseThere
//
//  Manager para orquestrar a busca em lote de fotos Look Around, com estado observável
//  para o botão "Buscar imagens (Look Around)" em Ajustes > Ferramentas.
//

import Foundation
import Observation
import OSLog

/// Orquestra a busca de fotos Look Around para todos os restaurantes que ainda não têm
/// uma imagem local (real ou artwork já seria irrelevante — este manager só olha para
/// `localImageFilename == nil`), com throttling sequencial: `LookAroundSnapshotService`
/// é explicitamente rate-limited pela Apple, então este manager nunca processa em
/// paralelo, ao contrário do `LocationEnrichmentManager`.
@MainActor
@Observable
final class LookAroundBatchManager {
  // MARK: - Observable State

  private(set) var isRunning = false
  private(set) var isCancelling = false
  private(set) var progress: Double = 0
  private(set) var currentRestaurantName: String?
  private(set) var processedCount = 0
  private(set) var totalCount = 0
  private(set) var lastResult: BatchResult?

  var statusMessage: String {
    if isCancelling {
      return "Cancelando..."
    }
    if isRunning {
      if let current = currentRestaurantName {
        return "Buscando: \(current)"
      }
      return "Iniciando..."
    } else if let result = lastResult {
      if result.cancelled {
        return "Cancelado: \(result.success) fotos encontradas"
      }
      return "Concluído: \(result.success) fotos encontradas, \(result.skipped) sem cobertura"
    }
    return "Pronto para buscar fotos Look Around"
  }

  // MARK: - Dependencies

  private var repository: RestaurantRepository?
  private var batchTask: Task<BatchResult, Never>?
  private let logger = Logger(subsystem: "ChooseThere", category: "LookAroundBatch")

  // MARK: - Public API

  func configure(with repository: RestaurantRepository) {
    self.repository = repository
  }

  /// Busca fotos Look Around para todos os restaurantes sem imagem local. Sequencial e
  /// throttled — nunca chame isto de um contexto por-card, apenas deste botão explícito.
  func start() async {
    guard !isRunning else {
      logger.warning("Look Around batch already running")
      return
    }
    guard let repository else {
      logger.error("LookAroundBatchManager not configured")
      return
    }

    isRunning = true
    isCancelling = false
    progress = 0
    processedCount = 0
    totalCount = 0
    currentRestaurantName = nil
    lastResult = nil

    logger.info("Starting Look Around batch fetch")

    batchTask = Task {
      await self.runBatch(repository: repository)
    }

    let result = await batchTask?.value ?? .empty

    lastResult = result
    isRunning = false
    isCancelling = false
    progress = result.cancelled ? progress : 1.0
    currentRestaurantName = nil
    batchTask = nil

    if result.cancelled {
      logger.info("Look Around batch was cancelled")
    } else {
      logger.info("Look Around batch completed")
    }
  }

  /// Cancela a busca em andamento.
  func cancel() {
    guard isRunning, let task = batchTask else {
      logger.info("No Look Around batch task to cancel")
      return
    }
    isCancelling = true
    task.cancel()
    logger.info("Look Around batch cancellation requested")
  }

  // MARK: - Private

  private func runBatch(repository: RestaurantRepository) async -> BatchResult {
    var successCount = 0
    var failedCount = 0
    var skippedCount = 0

    do {
      try Task.checkCancellation()

      let missing = try repository.fetchAll().filter { $0.localImageFilename == nil }
      totalCount = missing.count
      logger.info("Starting Look Around batch for \(missing.count) restaurants")

      for restaurant in missing {
        if Task.isCancelled {
          logger.info("Look Around batch cancelled by user")
          return .cancelled(success: successCount, failed: failedCount, skipped: skippedCount)
        }

        currentRestaurantName = restaurant.name

        if let filename = await LookAroundSnapshotService.shared.fetchSnapshot(for: restaurant) {
          do {
            try repository.updateImage(id: restaurant.id, localFilename: filename, source: "lookAround")
            successCount += 1
          } catch {
            failedCount += 1
          }
        } else {
          // Sem cobertura Look Around nesse local — caso comum, não é falha.
          skippedCount += 1
        }

        processedCount += 1
        progress = totalCount > 0 ? Double(processedCount) / Double(totalCount) : 1.0

        // Pequena pausa entre chamadas — MKLookAroundSnapshotter é rate-limited.
        do {
          try await Task.sleep(for: .milliseconds(400))
        } catch {
          logger.info("Look Around batch cancelled during throttle pause")
          return .cancelled(success: successCount, failed: failedCount, skipped: skippedCount)
        }
      }
    } catch is CancellationError {
      logger.info("Look Around batch cancelled")
      return .cancelled(success: successCount, failed: failedCount, skipped: skippedCount)
    } catch {
      logger.error("Look Around batch failed: \(error.localizedDescription)")
    }

    return BatchResult(success: successCount, failed: failedCount, skipped: skippedCount, cancelled: false)
  }
}
