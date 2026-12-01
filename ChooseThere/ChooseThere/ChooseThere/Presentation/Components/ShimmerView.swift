//
//  ShimmerView.swift
//  ChooseThere
//
//  Created by Vinicius Carvalho Marques on 12/30/25.
//

import SwiftUI

/// Efeito shimmer para skeleton loading, inspirado em Deliverio.
/// Usado como placeholder enquanto imagens/dados estão carregando (ex: NearbySkeletonCard).
struct ShimmerView: View {
  // MARK: - State

  @State private var phase: CGFloat = 0

  // MARK: - Configuration

  let cornerRadius: CGFloat

  init(cornerRadius: CGFloat = 0) {
    self.cornerRadius = cornerRadius
  }

  // MARK: - Body

  var body: some View {
    GeometryReader { geometry in
      ZStack {
        // Base color
        AppColors.divider

        // Shimmer gradient
        LinearGradient(
          gradient: Gradient(colors: [
            Color.clear,
            Color.white.opacity(0.4),
            Color.clear
          ]),
          startPoint: .leading,
          endPoint: .trailing
        )
        .frame(width: geometry.size.width * 0.6)
        .offset(x: -geometry.size.width + (phase * geometry.size.width * 2.2))
        .blur(radius: 2)
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    .onAppear {
      withAnimation(
        .linear(duration: 1.2)
        .repeatForever(autoreverses: false)
      ) {
        phase = 1
      }
    }
  }
}

// MARK: - Preview

#Preview("Shimmer") {
  ScrollView {
    VStack(spacing: 20) {
      ShimmerView(cornerRadius: 12)
        .frame(height: 120)
    }
    .padding()
  }
  .background(AppColors.background)
}
