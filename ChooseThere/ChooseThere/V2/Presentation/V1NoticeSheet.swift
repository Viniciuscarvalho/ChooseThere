//
//  V1NoticeSheet.swift
//  ChooseThere V2
//
//  The one-time notice for people who still have the v1 data (BR24.3, BR24.4).
//

import SwiftUI

struct V1NoticeSheet: View {
  static let importTitle = "Importar backup"
  static let dismissTitle = "Agora não"
  /// The last sentence says what to do when the old version is no longer on the device
  /// (F-21).
  static let bodyText =
    "Eles continuam no aparelho e não foram alterados. Para trazê-los para cá, faça um backup na versão anterior e importe o arquivo aqui. Se a versão anterior não está mais no aparelho, só um arquivo de backup que você já tenha feito traz esses dados."

  let onImport: () -> Void
  let onDismiss: () -> Void

  var body: some View {
    // The text scrolls and the two buttons stay pinned, so large text is never clipped.
    ScrollView {
      VStack(alignment: .leading, spacing: Theme.Space.l) {
        Text("Você tinha dados na versão anterior")
          .font(Theme.board)
          .foregroundStyle(Theme.textPrimary)
          .accessibilityAddTraits(.isHeader)
        Text(Self.bodyText)
          .foregroundStyle(Theme.textSecondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(Theme.Space.margin)
      .padding(.top, Theme.Space.l)
    }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      VStack(spacing: Theme.Space.l) {
        Button(Self.importTitle, action: onImport)
          .buttonStyle(CapsuleActionStyle())
          .accessibilityIdentifier("v1notice.import")
        Button(Self.dismissTitle, action: onDismiss)
          .buttonStyle(TextActionStyle())
          .frame(maxWidth: .infinity)
          .accessibilityIdentifier("v1notice.dismiss")
      }
      .padding(Theme.Space.margin)
      .background(Theme.background)
    }
    .background(Theme.background)
    .presentationDetents([.medium, .large])
  }
}
