//
//  Masthead.swift
//  ChooseThere V2
//
//  The top of the choosing screen: the two forks, the name, and the live count of places
//  in the running. It replaces the navigation title.
//

import SwiftUI

/// The icon's two forks. They clink when `clinks` changes.
struct ForkMark: View {
  let clinks: Int
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  private let style = StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)

  var body: some View {
    ZStack {
      ForkShape().stroke(Theme.accent, style: style)
        .keyframeAnimator(initialValue: 14.0, trigger: clinks) { view, angle in
          view.rotationEffect(.degrees(reduceMotion ? 12 : -angle), anchor: .bottom)
        } keyframes: { _ in
          KeyframeTrack {
            SpringKeyframe(2, duration: 0.12)
            SpringKeyframe(19, duration: 0.2)
            SpringKeyframe(14, duration: 0.25)
          }
        }
      ForkShape().stroke(Theme.accent, style: style)
        .keyframeAnimator(initialValue: 14.0, trigger: clinks) { view, angle in
          view.rotationEffect(.degrees(reduceMotion ? 12 : angle), anchor: .bottom)
        } keyframes: { _ in
          KeyframeTrack {
            SpringKeyframe(2, duration: 0.12)
            SpringKeyframe(19, duration: 0.2)
            SpringKeyframe(14, duration: 0.25)
          }
        }
    }
    .frame(width: 18, height: 34)
    .frame(width: Theme.target, height: Theme.target)
    .contentShape(Rectangle())
    .accessibilityHidden(true)
  }
}

struct Masthead: View {
  /// How many places are in the running; nil while it is not known.
  let count: Int?
  let onSettings: (() -> Void)?
  @State private var clinks = 0
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    HStack(spacing: 0) {
      ForkMark(clinks: clinks)
        .onTapGesture { clinks += 1 }
        .sensoryFeedback(.impact(weight: .medium), trigger: clinks)
      wordmark
      Spacer(minLength: Theme.Space.s)
      if let count, !dynamicTypeSize.isAccessibilitySize {
        VStack(alignment: .trailing, spacing: 0) {
          Text("\(count)")
            .font(.system(.title2, design: .default, weight: .black))
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(count)))
            .foregroundStyle(Theme.textPrimary)
          Text("na disputa")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Theme.textSecondary)
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.35), value: count)
        .accessibilityHidden(true)
        .padding(.trailing, Theme.Space.s)
      }
      if let onSettings {
        Button(action: onSettings) {
          Image(systemName: "gearshape")
            .frame(minWidth: Theme.target, minHeight: Theme.target)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Ajustes")
        .accessibilityIdentifier("sortear.settings")
      }
    }
    .padding(.horizontal, Theme.Space.margin)
    .padding(.top, Theme.Space.xs)
    .background(Theme.background)
    .onChange(of: count) { clinks += 1 }
  }

  private var wordmark: some View {
    (Text("escolhe ").foregroundStyle(Theme.textPrimary)
      + Text("aí").foregroundStyle(Theme.accent))
      .font(.system(.title2, weight: .black))
      .tracking(-0.6)
      .lineLimit(1)
      .minimumScaleFactor(0.7)
      .accessibilityLabel("Escolhe Aí")
      .accessibilityAddTraits(.isHeader)
  }
}
