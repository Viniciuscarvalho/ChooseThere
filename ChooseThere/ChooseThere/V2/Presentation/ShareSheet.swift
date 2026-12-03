//
//  ShareSheet.swift
//  ChooseThere V2
//
//  The system share sheet for the backup file; the temporary file goes away when the
//  sheet finishes, whether the person shared or canceled (BR24.5).
//

import SwiftUI
import UIKit

struct ShareSheet: UIViewControllerRepresentable {
  let url: URL
  let onFinish: () -> Void

  func makeUIViewController(context: Context) -> UIActivityViewController {
    let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
    controller.completionWithItemsHandler = { _, _, _, _ in onFinish() }
    return controller
  }

  func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
