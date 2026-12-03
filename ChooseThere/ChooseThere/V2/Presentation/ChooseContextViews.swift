//
//  ChooseContextViews.swift
//  ChooseThere V2
//
//  The three menus of the choosing screen (source, distance, company) and the empty
//  states with their way out (BR11.1 to BR11.5, BR12.3).
//

import SwiftUI
import UIKit

/// Source, distance and company, remembered for the next time (BR11.4).
struct ContextMenus: View {
  let model: SortearModel
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    let layout =
      dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.xs))
      : AnyLayout(FlowLayout(spacing: Theme.Space.m))
    layout {
      sourceMenu
      distanceMenu
      companyMenu
    }
    .font(Theme.meta)
  }

  private var sourceMenu: some View {
    Menu {
      Button("Minha lista") { model.setSource(.myList) }
        .accessibilityIdentifier("sortear.source.myList")
      Button("Perto de mim") { model.setSource(.nearby) }
        .disabled(!model.canChooseNearby)
        .accessibilityIdentifier("sortear.source.nearby")
    } label: {
      menuLabel(model.source == .myList ? "Minha lista" : "Perto de mim")
    }
    .accessibilityLabel("Fonte dos lugares")
    .accessibilityValue(model.source == .myList ? "Minha lista" : "Perto de mim")
    .accessibilityIdentifier("sortear.source")
  }

  private var distanceMenu: some View {
    Menu {
      ForEach(DistanceLimit.allCases, id: \.self) { limit in
        Button(limit.title) { model.setDistance(limit) }
          .accessibilityIdentifier("sortear.distance.\(limit.rawValue)")
      }
    } label: {
      menuLabel(model.distance.title)
    }
    .disabled(!model.canChooseDistance)
    .accessibilityLabel("Distância")
    .accessibilityValue(
      model.canChooseDistance ? model.distance.title : "indisponível sem localização"
    )
    .accessibilityIdentifier("sortear.distance")
  }

  private var companyMenu: some View {
    Menu {
      Button("Normal") { model.setCompany(.normal) }
        .accessibilityIdentifier("sortear.company.normal")
      Button("A dois") { model.setCompany(.duo) }
        .accessibilityIdentifier("sortear.company.duo")
    } label: {
      menuLabel(model.company == .normal ? "Normal" : "A dois")
    }
    .accessibilityLabel("Companhia")
    .accessibilityValue(model.company == .normal ? "Normal" : "A dois")
    .accessibilityIdentifier("sortear.company")
  }

  private func menuLabel(_ text: String) -> some View {
    Label(text, systemImage: "chevron.down")
      .labelStyle(TrailingIconLabelStyle())
      .foregroundStyle(Theme.textSecondary)
      .frame(minHeight: Theme.target)
      .contentShape(Rectangle())
  }
}

private struct TrailingIconLabelStyle: LabelStyle {
  func makeBody(configuration: Configuration) -> some View {
    HStack(spacing: Theme.Space.xs) {
      configuration.title
      configuration.icon.imageScale(.small)
    }
  }
}

extension DistanceLimit {
  var title: String {
    switch self {
    case .km1: "até 1 km"
    case .km3: "até 3 km"
    case .km10: "até 10 km"
    case .any: "qualquer distância"
    }
  }
}

extension DistanceLimit: CaseIterable {
  nonisolated static var allCases: [DistanceLimit] { [.km1, .km3, .km10, .any] }
}

/// Says what happened and offers the way out; never a dead end (BR11.1 to BR11.3).
struct EmptyStateView: View {
  let state: EmptyState
  let retry: () -> Void
  /// "Adicionar um lugar": opens the editor (BR11.3).
  var addPlace: () -> Void = {}
  @Environment(\.openURL) private var openURL

  var body: some View {
    VStack(spacing: Theme.Space.s) {
      Text(verbatim: state.message)
        .font(Theme.meta)
        .foregroundStyle(Theme.textSecondary)
        .multilineTextAlignment(.center)
        .accessibilityIdentifier("sortear.reason")
      switch state.kind {
      case .noLocation:
        Button("Abrir os Ajustes") {
          if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        }
        .buttonStyle(TextActionStyle())
        .accessibilityIdentifier("sortear.openSettings")
      case .searchFailed, .offline:
        Button("Tentar de novo", action: retry)
          .buttonStyle(TextActionStyle())
          .accessibilityIdentifier("sortear.searchRetry")
      case .emptyList:
        Button("Adicionar um lugar", action: addPlace)
          .buttonStyle(TextActionStyle())
          .accessibilityIdentifier("sortear.addPlace")
      case .zeroResults, .onlyWouldNotReturn:
        EmptyView()
      }
    }
  }
}
