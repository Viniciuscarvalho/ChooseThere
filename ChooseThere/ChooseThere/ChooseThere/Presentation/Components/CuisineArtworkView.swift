//
//  CuisineArtworkView.swift
//  ChooseThere
//
//  Generated, deterministic visual identity for a restaurant with no real photo.
//

import SwiftUI

/// Generated visual identity for a restaurant that has no real photo.
///
/// Every restaurant always renders *something* intentional — a layered gradient in its
/// cuisine's palette, the cuisine's icon, and a decorative secondary icon — with enough
/// per-restaurant variation (seeded from a stable hash of its id) that two `.japonesa`
/// restaurants don't look identical. This is the backend-free answer to "give users a
/// clear idea of what the food and restaurant are like" when there's no dish or venue
/// photo available: zero licensing risk, zero network calls, 100% coverage.
///
/// IMPORTANT: variation is seeded via FNV-1a over the id's UTF-8 bytes, never
/// `String.hashValue` — Swift randomizes that seed per process launch, which would make
/// the artwork change every time the app restarts instead of staying stable per restaurant.
struct CuisineArtworkView: View {
  let cuisine: Cuisine
  let seed: String

  private var variation: Variation {
    Variation(hash: Self.fnv1aHash(seed))
  }

  var body: some View {
    GeometryReader { proxy in
      let side = min(proxy.size.width, proxy.size.height)

      ZStack {
        LinearGradient(
          colors: [
            cuisine.primaryColor.opacity(0.22),
            cuisine.secondaryColor.opacity(0.16),
            cuisine.primaryColor.opacity(0.08),
          ],
          startPoint: variation.gradientStart,
          endPoint: variation.gradientEnd
        )

        decorativeCircle(diameter: proxy.size.height * 0.9)
          .offset(x: proxy.size.width * variation.circleOffsetX, y: -proxy.size.height * 0.35)

        decorativeCircle(diameter: proxy.size.height * 0.55)
          .offset(x: -proxy.size.width * variation.circleOffsetX, y: proxy.size.height * 0.4)

        VStack(spacing: max(4, side * 0.04)) {
          Image(systemName: cuisine.icon)
            .font(.system(size: side * 0.26, weight: .medium))
            .foregroundStyle(cuisine.primaryColor.opacity(0.55))
            .rotationEffect(.degrees(variation.iconRotation))

          Image(systemName: cuisine.decorativeIcon)
            .font(.system(size: side * 0.11, weight: .regular))
            .foregroundStyle(cuisine.secondaryColor.opacity(0.5))
        }
      }
      .frame(width: proxy.size.width, height: proxy.size.height)
    }
    .background(AppColors.surface)
    .clipped()
    .accessibilityHidden(true)
  }

  private func decorativeCircle(diameter: CGFloat) -> some View {
    Circle()
      .fill(cuisine.secondaryColor.opacity(0.10))
      .frame(width: diameter, height: diameter)
  }

  // MARK: - Deterministic Variation

  private struct Variation {
    let gradientStart: UnitPoint
    let gradientEnd: UnitPoint
    let circleOffsetX: CGFloat
    let iconRotation: Double

    init(hash: UInt64) {
      let anglePool: [(UnitPoint, UnitPoint)] = [
        (.topLeading, .bottomTrailing),
        (.top, .bottom),
        (.topTrailing, .bottomLeading),
        (.leading, .trailing),
      ]
      let (start, end) = anglePool[Int(hash % UInt64(anglePool.count))]
      gradientStart = start
      gradientEnd = end
      circleOffsetX = (hash % 2 == 0) ? 0.28 : -0.28
      iconRotation = Double((hash / 7) % 13) - 6 // -6...6 degrees
    }
  }

  /// FNV-1a over UTF-8 bytes — deterministic across launches, unlike `String.hashValue`.
  private static func fnv1aHash(_ string: String) -> UInt64 {
    var hash: UInt64 = 0xcbf2_9ce4_8422_2325
    let prime: UInt64 = 0x0000_0100_0000_01b3
    for byte in string.utf8 {
      hash ^= UInt64(byte)
      hash = hash &* prime
    }
    return hash
  }
}

// MARK: - Preview

#Preview {
  ScrollView {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))], spacing: 12) {
      ForEach(Cuisine.allCases) { cuisine in
        VStack(spacing: 4) {
          CuisineArtworkView(cuisine: cuisine, seed: cuisine.rawValue)
            .frame(height: 120)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
          Text(cuisine.displayName)
            .font(.caption)
        }
      }
    }
    .padding()
  }
}
