//
//  PlateScene.swift
//  ChooseThere V2
//
//  The app's own picture for "nothing here" and "something broke": the plate and the two
//  forks of the icon, with one prop per situation. It arrives once, answers a tap, and
//  never loops (Reduce Motion: it is simply there).
//

import SwiftUI

/// A fork in one stroke: three tines, a cup and a handle.
nonisolated struct ForkShape: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    let w = rect.width
    let h = rect.height
    for x in [0.22, 0.5, 0.78] {
      path.move(to: CGPoint(x: rect.minX + w * x, y: rect.minY + h * 0.02))
      path.addLine(to: CGPoint(x: rect.minX + w * x, y: rect.minY + h * 0.34))
    }
    path.move(to: CGPoint(x: rect.minX + w * 0.22, y: rect.minY + h * 0.34))
    path.addQuadCurve(
      to: CGPoint(x: rect.minX + w * 0.78, y: rect.minY + h * 0.34),
      control: CGPoint(x: rect.midX, y: rect.minY + h * 0.62))
    path.move(to: CGPoint(x: rect.midX, y: rect.minY + h * 0.48))
    path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - h * 0.02))
    return path
  }
}

/// A map pin: a drop with a hole.
private nonisolated struct PinShape: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    let r = rect.width / 2
    let center = CGPoint(x: rect.midX, y: rect.minY + r)
    path.addArc(
      center: center, radius: r, startAngle: .degrees(150), endAngle: .degrees(30),
      clockwise: false)
    path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
    path.closeSubpath()
    return path
  }
}

private nonisolated struct CrackShape: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    path.move(to: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.minY + rect.height * 0.2))
    path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.38, y: rect.minY + rect.height * 0.46))
    path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.3, y: rect.minY + rect.height * 0.6))
    path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.62, y: rect.minY + rect.height * 0.82))
    path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.88, y: rect.minY + rect.height * 0.98))
    return path
  }
}

struct PlateScene: View {
  enum Prop {
    /// Nothing marked yet: a pin lands on the plate.
    case pin
    /// Filters leave nothing: a dashed ring closes around it.
    case filters
    /// Something broke: the plate cracks and tilts.
    case crack
    /// No connection.
    case offline
    /// Location is off: a pin and a ring that asks where you are.
    case locate
    /// No visits yet: the first stamp waits.
    case stamp
  }

  let prop: Prop
  @State private var arrived = false
  @State private var nudges = 0
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private let line = StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round)

  var body: some View {
    ZStack {
      fork(side: -1)
      fork(side: 1)
      plate
      propView
    }
    .frame(width: 240, height: 150)
    .contentShape(Rectangle())
    .onTapGesture { nudges += 1 }
    .sensoryFeedback(.impact(weight: .light), trigger: nudges)
    .accessibilityHidden(true)
    .task {
      guard !arrived else { return }
      if reduceMotion {
        arrived = true
      } else {
        try? await Task.sleep(for: .milliseconds(60))
        arrived = true
      }
    }
  }

  private var spring: Animation? {
    reduceMotion ? nil : .spring(response: 0.62, dampingFraction: 0.6)
  }

  private func fork(side: CGFloat) -> some View {
    ForkShape()
      .stroke(Theme.textPrimary, style: line)
      .frame(width: 26, height: 84)
      .rotationEffect(.degrees(arrived ? 7 * Double(side) : 55 * Double(side)))
      .offset(x: (arrived ? 92 : 150) * side, y: arrived ? 4 : 30)
      .opacity(arrived ? 1 : 0)
      .animation(spring, value: arrived)
  }

  private var plate: some View {
    ZStack {
      Circle().stroke(Theme.textPrimary, style: line)
      Circle().stroke(Theme.separator, lineWidth: 2).padding(14)
    }
    .frame(width: 116, height: 116)
    .keyframeAnimator(initialValue: 0.0, trigger: nudges) { view, angle in
      view.rotationEffect(.degrees(reduceMotion ? 0 : angle))
    } keyframes: { _ in
      KeyframeTrack {
        SpringKeyframe(10, duration: 0.14)
        SpringKeyframe(-7, duration: 0.18)
        SpringKeyframe(3, duration: 0.18)
        SpringKeyframe(0, duration: 0.2)
      }
    }
    .rotationEffect(.degrees(prop == .crack && arrived ? -8 : 0))
    .animation(spring, value: arrived)
  }

  @ViewBuilder
  private var propView: some View {
    switch prop {
    case .pin:
      pin(accentRing: false)
    case .locate:
      pin(accentRing: true)
    case .filters:
      Circle()
        .trim(from: 0, to: arrived ? 1 : 0)
        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [2, 9]))
        .rotationEffect(.degrees(-90))
        .frame(width: 80, height: 80)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.9).delay(0.3), value: arrived)
    case .crack:
      CrackShape()
        .trim(from: 0, to: arrived ? 1 : 0)
        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
        .frame(width: 70, height: 60)
        .rotationEffect(.degrees(-8))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.45).delay(0.35), value: arrived)
    case .offline:
      Image(systemName: "wifi.slash")
        .font(.system(size: 36, weight: .bold))
        .foregroundStyle(Theme.accent)
        .scaleEffect(arrived ? 1 : 0.4)
        .opacity(arrived ? 1 : 0)
        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.55).delay(0.3), value: arrived)
    case .stamp:
      ZStack {
        Circle().stroke(Theme.accent, style: StrokeStyle(lineWidth: 4, dash: [3, 7]))
        Image(systemName: "checkmark")
          .font(.system(size: 26, weight: .black))
          .foregroundStyle(Theme.accent)
          .scaleEffect(arrived ? 1 : 2.2)
          .opacity(arrived ? 1 : 0)
          .rotationEffect(.degrees(arrived ? -10 : 0))
      }
      .frame(width: 66, height: 66)
      .animation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.5).delay(0.4), value: arrived)
    }
  }

  private func pin(accentRing: Bool) -> some View {
    ZStack {
      if accentRing {
        Circle()
          .stroke(Theme.accent.opacity(arrived ? 0 : 0.8), lineWidth: 3)
          .frame(width: 30, height: 30)
          .scaleEffect(arrived ? 3.2 : 0.6)
          .animation(reduceMotion ? nil : .easeOut(duration: 1.1).delay(0.5), value: arrived)
      }
      PinShape()
        .fill(Theme.accent)
        .frame(width: 26, height: 36)
        .overlay(alignment: .top) {
          Circle().fill(Theme.background).frame(width: 9, height: 9).padding(.top, 8)
        }
        .offset(y: arrived ? -6 : -90)
        .opacity(arrived ? 1 : 0)
        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.45).delay(0.25), value: arrived)
    }
  }
}

/// The scene, a short headline, the reason and the one way out.
struct StateCard: View {
  let prop: PlateScene.Prop
  let title: String
  let message: String
  var messageID: String?
  var action: (title: String, id: String, run: () -> Void)?

  var body: some View {
    VStack(spacing: Theme.Space.m) {
      PlateScene(prop: prop)
      Text(verbatim: title)
        .font(Theme.board)
        .tracking(Theme.nameTracking)
        .foregroundStyle(Theme.textPrimary)
        .multilineTextAlignment(.center)
        .accessibilityAddTraits(.isHeader)
      Text(verbatim: message)
        .font(Theme.meta)
        .foregroundStyle(Theme.textSecondary)
        .multilineTextAlignment(.center)
        .accessibilityIdentifier(messageID ?? "")
      if let action {
        Button(action.title, action: action.run)
          .buttonStyle(CapsuleActionStyle())
          .padding(.top, Theme.Space.s)
          .accessibilityIdentifier(action.id)
      }
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, Theme.Space.l)
    .accessibilityElement(children: .contain)
  }
}
