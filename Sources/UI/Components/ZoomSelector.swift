import SwiftUI
import UIKit

/// Collapsed Zoom Preset Pill (`code.json` overlays.whenZoomCollapsed.bottomCenter):
/// - `surfaceFloating` capsule (`rgba(25,25,25,0.55)`), zero borders around numbers
/// - Active text in `#FFC107` formatted `{value}×`; inactive text in `#FFFFFF` formatted `{value}`
/// - Tap preset for immediate spring zoom (NEVER triggers arc expand on tap!)
/// - Long press (0.2s) + horizontal drag expands into pure-SwiftUI `ZoomArcDial` (1×..20×)
public struct ZoomSelector: View {
    @ObservedObject var state: CameraState
    @State private var isLongDragging: Bool = false
    @State private var dragStartZoom: CGFloat = 1.0
    @State private var lastCrossedInt: Int = 1

    public init(state: CameraState) {
        self.state = state
    }

    public var body: some View {
        let presets = state.activeZoomPresets

        HStack(spacing: DesignTokens.ZoomPill.itemSpacing) {
            ForEach(presets, id: \.self) { preset in
                let isSelected = isPresetActive(preset, in: presets)
                Button(action: {
                    state.hapticLight()
                    withAnimation(DesignTokens.Motion.zoomSnap) {
                        state.setZoom(preset)
                    }
                }) {
                    Text(labelForPreset(preset, isSelected: isSelected))
                        .font(isSelected ? DesignTokens.Typography.zoomActive : DesignTokens.Typography.zoomInactive)
                        .foregroundColor(
                            isSelected
                                ? DesignTokens.Colors.accentActive
                                : DesignTokens.Colors.textPrimary
                        )
                        .frame(minWidth: 28, minHeight: DesignTokens.ZoomPill.pillHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, DesignTokens.ZoomPill.capsuleHorizontalPadding)
        .frame(height: DesignTokens.ZoomPill.pillHeight)
        .background(
            Capsule()
                .fill(DesignTokens.Colors.surfaceFloating)
        )
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.22)
                .sequenced(before: DragGesture(minimumDistance: 0))
                .onChanged { value in
                    // IMPORTANT: Only expand on `.second(true, ...)` (after 0.22s hold completes),
                    // NEVER on `.first(true)` (which fires immediately on every tap down).
                    switch value {
                    case .second(true, let drag):
                        if !isLongDragging {
                            beginArcDrag()
                        }
                        if let drag {
                            applyLogarithmicZoom(translationX: drag.translation.width)
                        }
                    default:
                        break
                    }
                }
                .onEnded { _ in
                    if isLongDragging {
                        isLongDragging = false
                        state.scheduleZoomAutoCollapse(delay: 1.0)
                    }
                }
        )
    }

    private func beginArcDrag() {
        isLongDragging = true
        dragStartZoom = state.zoomFactor
        lastCrossedInt = max(1, Int(state.zoomFactor.rounded(.down)))
        state.hapticLight()
        state.setZoomExpanded(true)
    }

    private func applyLogarithmicZoom(translationX: CGFloat) {
        let minZ = max(1.0, state.capabilities.minZoom)
        let maxZ = max(minZ, state.maxAllowedZoom)
        guard maxZ > minZ else { return }

        let logMin = log(Double(minZ))
        let logMax = log(Double(maxZ))
        let startLog = log(Double(max(minZ, dragStartZoom)))
        let deltaLog = Double(translationX / 240.0) * (logMax - logMin)
        let nextZoom = CGFloat(exp(min(logMax, max(logMin, startLog + deltaLog))))
        state.setZoom(nextZoom)

        let crossed = max(1, Int(nextZoom.rounded(.down)))
        if crossed != lastCrossedInt {
            lastCrossedInt = crossed
            state.hapticLight()
        }
    }

    private func nearestPreset(to factor: CGFloat, in presets: [CGFloat]) -> CGFloat {
        presets.min(by: { abs($0 - factor) < abs($1 - factor) }) ?? 1.0
    }

    private func isPresetActive(_ preset: CGFloat, in presets: [CGFloat]) -> Bool {
        abs(nearestPreset(to: state.zoomFactor, in: presets) - preset) < 0.001
    }

    private func labelForPreset(_ preset: CGFloat, isSelected: Bool) -> String {
        let val = isSelected ? state.zoomFactor : preset
        let roundedInt = val.rounded()
        if abs(val - roundedInt) < 0.05 {
            return isSelected ? "\(Int(roundedInt))×" : "\(Int(roundedInt))"
        }
        return isSelected ? String(format: "%.1f×", val) : String(format: "%.1f", val)
    }
}

/// Expanded Semi-Circle Zoom Arc Dial (`code.json` overlays.whenZoomExpanded.component):
/// - Pure SwiftUI `ZStack` + rotated `Rectangle`/`Text` ticks + `Circle` backdrop (ZERO `Canvas` — 100% crash-free on HakiOS!)
/// - Top-center `#FFC107` vertical indicator tick + `{currentZoom}×` readout below
/// - Logarithmic major & minor ticks up to **20×** (Photo) / **6×** (Video)
/// - Interactive horizontal drag with light integer-mark haptics & 1.0s auto-collapse
public struct ZoomArcDial: View {
    @ObservedObject var state: CameraState
    @State private var dragStartZoom: CGFloat? = nil
    @State private var lastCrossedInt: Int = 1

    public init(state: CameraState) {
        self.state = state
    }

    private let dialWidth: CGFloat = 330
    private let dialHeight: CGFloat = 108
    private let arcRadius: CGFloat = 200
    private let maxHalfAngleDeg: Double = 36.0

    public var body: some View {
        let minZ = max(1.0, state.capabilities.minZoom)
        let maxZ = max(minZ + 0.1, state.maxAllowedZoom)
        let majors = state.zoomArcMajorMarks
        let logMin = log(Double(minZ))
        let logMax = log(Double(maxZ))
        let curNorm = (log(Double(max(minZ, min(maxZ, state.zoomFactor)))) - logMin) / max(0.001, logMax - logMin)

        ZStack(alignment: .bottom) {
            // Pure SwiftUI circular arc backdrop + rotated tick ring (no Canvas / offscreen shader)
            ZStack {
                Circle()
                    .fill(DesignTokens.Colors.surfaceFloating)
                    .overlay(
                        Circle()
                            .stroke(DesignTokens.Colors.hairlineWhite15, lineWidth: 0.75)
                    )
                    .frame(width: arcRadius * 2, height: arcRadius * 2)

                // Minor ticks
                ForEach(0...36, id: \.self) { i in
                    let frac = Double(i) / 36.0
                    let deg = (frac - curNorm) * (maxHalfAngleDeg * 2.0)
                    if abs(deg) <= 40.0 {
                        let fade = max(0.18, 1.0 - abs(deg) / 42.0)
                        VStack {
                            Rectangle()
                                .fill(DesignTokens.Colors.scaleTickMinor.opacity(fade))
                                .frame(width: 1.0, height: 8)
                                .padding(.top, 10)
                            Spacer()
                        }
                        .frame(width: 10, height: arcRadius * 2)
                        .rotationEffect(.degrees(deg))
                    }
                }

                // Major ticks + labels
                ForEach(majors, id: \.self) { mark in
                    let norm = (log(Double(mark)) - logMin) / max(0.001, logMax - logMin)
                    let deg = (norm - curNorm) * (maxHalfAngleDeg * 2.0)
                    if abs(deg) <= 38.0 {
                        let fade = max(0.25, 1.0 - abs(deg) / 42.0)
                        VStack(spacing: 4) {
                            Rectangle()
                                .fill(DesignTokens.Colors.textPrimary.opacity(fade))
                                .frame(width: 1.6, height: 14)
                                .padding(.top, 8)
                            Text("\(Int(mark))")
                                .font(DesignTokens.Typography.miSans(size: 11, weight: .semibold, monospacedDigits: true))
                                .foregroundColor(DesignTokens.Colors.textPrimary.opacity(fade))
                            Spacer()
                        }
                        .frame(width: 30, height: arcRadius * 2)
                        .rotationEffect(.degrees(deg))
                    }
                }
            }
            .offset(y: arcRadius - dialHeight + 14)
            .frame(width: dialWidth, height: dialHeight, alignment: .top)
            .clipped()

            // Fixed top-center active yellow needle + live readout below
            VStack(spacing: 4) {
                Capsule()
                    .fill(DesignTokens.Colors.accentActive)
                    .frame(width: 2.5, height: 18)

                Text(formattedZoom(state.zoomFactor))
                    .font(DesignTokens.Typography.zoomScrubTip)
                    .foregroundColor(DesignTokens.Colors.accentActive)
            }
            .padding(.bottom, 12)
        }
        .frame(width: dialWidth, height: dialHeight)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { value in
                    state.cancelZoomAutoCollapse()
                    if dragStartZoom == nil {
                        dragStartZoom = state.zoomFactor
                        lastCrossedInt = max(1, Int(state.zoomFactor.rounded(.down)))
                    }
                    let base = dragStartZoom ?? state.zoomFactor
                    let startLog = log(Double(max(minZ, base)))
                    let deltaLog = Double(-value.translation.width / 220.0) * (logMax - logMin)
                    let nextZoom = CGFloat(exp(min(logMax, max(logMin, startLog + deltaLog))))
                    state.setZoom(nextZoom)

                    let crossed = max(1, Int(nextZoom.rounded(.down)))
                    if crossed != lastCrossedInt {
                        lastCrossedInt = crossed
                        state.hapticLight()
                    }
                }
                .onEnded { _ in
                    dragStartZoom = nil
                    state.scheduleZoomAutoCollapse(delay: 1.0)
                }
        )
    }

    private func formattedZoom(_ z: CGFloat) -> String {
        let roundedInt = z.rounded()
        if abs(z - roundedInt) < 0.05 {
            return "\(Int(roundedInt))×"
        }
        return String(format: "%.1f×", z)
    }
}
