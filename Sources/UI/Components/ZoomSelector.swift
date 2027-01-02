import SwiftUI
import UIKit

/// Collapsed HyperOS Zoom Preset Pill (`1×` `2` `3`):
/// - Frosted dark glass pill (`HyperOSGlassSurface` respecting `enableLiveBlur`)
/// - Active value in amber `#FFC107` with `×`, subtle dark circular fill, ZERO outline border
/// - Inactive values in crisp white `#FFFFFF` without `×`
/// - Tap preset for smooth spring zoom; long-press (0.2s) + horizontal drag expands full-width `ZoomArcDial`
public struct ZoomSelector: View {
    @ObservedObject var state: CameraState
    @Namespace private var zoomNS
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
                    ZStack {
                        if isSelected {
                            Circle()
                                .fill(DesignTokens.Colors.zoomActiveCircleFill)
                                .frame(
                                    width: DesignTokens.ZoomPill.activeCircleDiameter,
                                    height: DesignTokens.ZoomPill.activeCircleDiameter
                                )
                                .matchedGeometryEffect(id: "zoomActiveFill", in: zoomNS)
                        }

                        Text(labelForPreset(preset, isSelected: isSelected))
                            .font(isSelected ? DesignTokens.Typography.zoomActive : DesignTokens.Typography.zoomInactive)
                            .foregroundColor(
                                isSelected
                                    ? DesignTokens.Colors.accentActive
                                    : DesignTokens.Colors.textPrimary
                            )
                    }
                    .frame(
                        width: DesignTokens.ZoomPill.activeCircleDiameter,
                        height: DesignTokens.ZoomPill.activeCircleDiameter
                    )
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, DesignTokens.ZoomPill.capsuleHorizontalPadding)
        .frame(height: DesignTokens.ZoomPill.pillHeight)
        .background(
            HyperOSGlassSurface(
                shape: Capsule(),
                enableLiveBlur: state.enableLiveBlur,
                material: .ultraThinMaterial,
                darkTintOpacity: 0.32,
                fallbackColor: DesignTokens.Colors.surfaceFloating
            )
        )
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.20)
                .sequenced(before: DragGesture(minimumDistance: 0))
                .onChanged { value in
                    // Only expand once 0.20s LongPress completes (`.second`), never on tap-down (`.first`).
                    switch value {
                    case .second(true, let drag):
                        state.cancelZoomAutoCollapse()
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
        state.cancelZoomAutoCollapse()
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

/// Full-Width Semi-Circular HyperOS Zoom Arc Dial:
/// - Full screen width via `GeometryReader`, height `176pt`, circle radius `248pt`
/// - Exact shared angle mapping for major ticks & polar-positioned upright numeric labels
/// - Automatically hides/fades any rotating scale label near the active zoom (`abs(val - current) < 0.25`
///   or angular distance `< 12°` from top center) so it NEVER overlaps the fixed amber active label (`1×` / `24mm`)
/// - Pure SwiftUI `ZStack` (ZERO `Canvas`, 100% crash-free on HakiOS)
public struct ZoomArcDial: View {
    @ObservedObject var state: CameraState
    @State private var dragStartZoom: CGFloat? = nil
    @State private var lastCrossedInt: Int = 1

    public init(state: CameraState) {
        self.state = state
    }

    private let dialHeight: CGFloat = 176
    private let arcRadius: CGFloat = 248
    private let labelInset: CGFloat = 42
    private let maxHalfAngleDeg: Double = 58.0

    /// Single source of truth for mapping any zoom value -> angle in degrees relative to top center (0°).
    private func angleDegrees(forZoom value: CGFloat, minZ: CGFloat, maxZ: CGFloat, curNorm: Double) -> Double {
        let logMin = log(Double(minZ))
        let logMax = log(Double(maxZ))
        let clampedVal = Double(max(minZ, min(maxZ, value)))
        let norm = (log(clampedVal) - logMin) / max(0.001, logMax - logMin)
        return (norm - curNorm) * (maxHalfAngleDeg * 2.0)
    }

    public var body: some View {
        let minZ = max(1.0, state.capabilities.minZoom)
        let maxZ = max(minZ + 0.1, state.maxAllowedZoom)
        let majors = state.zoomArcMajorMarks
        let logMin = log(Double(minZ))
        let logMax = log(Double(maxZ))
        let curNorm = (log(Double(max(minZ, min(maxZ, state.zoomFactor)))) - logMin) / max(0.001, logMax - logMin)

        GeometryReader { geo in
            let fullWidth = geo.size.width
            let arcCenter = CGPoint(x: fullWidth * 0.5, y: arcRadius + 16)

            ZStack(alignment: .top) {
                // Semi-circular frosted arc + radial ticks
                ZStack {
                    HyperOSGlassSurface(
                        shape: Circle(),
                        enableLiveBlur: state.enableLiveBlur,
                        material: .ultraThinMaterial,
                        darkTintOpacity: 0.34,
                        fallbackColor: DesignTokens.Colors.surfaceFloating
                    )
                    .overlay(
                        Circle()
                            .stroke(DesignTokens.Colors.hairlineWhite20, lineWidth: 0.85)
                    )
                    .frame(width: arcRadius * 2, height: arcRadius * 2)

                    // Minor radial ticks along logarithmic arc
                    ForEach(0...54, id: \.self) { i in
                        let frac = Double(i) / 54.0
                        let deg = (frac - curNorm) * (maxHalfAngleDeg * 2.0)
                        if abs(deg) <= 56.0 {
                            let fade = max(0.18, 1.0 - abs(deg) / 60.0)
                            VStack {
                                Rectangle()
                                    .fill(DesignTokens.Colors.scaleTickMinor.opacity(fade))
                                    .frame(width: 1.0, height: 10)
                                    .padding(.top, 12)
                                Spacer()
                            }
                            .frame(width: 10, height: arcRadius * 2)
                            .rotationEffect(.degrees(deg))
                        }
                    }

                    // Major radial ticks using the exact same angle-mapping function as labels
                    ForEach(majors, id: \.self) { mark in
                        let deg = angleDegrees(forZoom: mark, minZ: minZ, maxZ: maxZ, curNorm: curNorm)
                        if abs(deg) <= 54.0 {
                            let fade = max(0.25, 1.0 - abs(deg) / 58.0)
                            VStack {
                                Rectangle()
                                    .fill(DesignTokens.Colors.textPrimary.opacity(fade))
                                    .frame(width: 1.8, height: 18)
                                    .padding(.top, 8)
                                Spacer()
                            }
                            .frame(width: 14, height: arcRadius * 2)
                            .rotationEffect(.degrees(deg))
                        }
                    }
                }
                .frame(width: arcRadius * 2, height: arcRadius * 2)
                .position(arcCenter)

                // Upright polar-positioned numeric labels (exact shared angle, hidden near active top center)
                ForEach(majors, id: \.self) { mark in
                    let deg = angleDegrees(forZoom: mark, minZ: minZ, maxZ: maxZ, curNorm: curNorm)
                    let angDist = abs(deg)
                    let valDist = abs(mark - state.zoomFactor)
                    let edgeFade = max(0.0, min(1.0, 1.0 - angDist / 56.0))
                    // Hide completely if close to active zoom (< 0.25) or within 12° of top center; smooth ramp 12°..18°
                    let centerClearance: Double = (valDist < 0.25 || angDist < 12.0)
                        ? 0.0
                        : min(1.0, (angDist - 12.0) / 6.0)
                    let finalOpacity = edgeFade * centerClearance

                    if angDist <= 54.0 && finalOpacity > 0.01 {
                        let rad = (deg - 90.0) * Double.pi / 180.0
                        let rLabel = arcRadius - labelInset
                        let lx = arcCenter.x + CGFloat(cos(rad)) * rLabel
                        let ly = arcCenter.y + CGFloat(sin(rad)) * rLabel

                        Text("\(Int(mark))")
                            .font(DesignTokens.Typography.miSans(size: 12, weight: .semibold, monospacedDigits: true))
                            .foregroundColor(DesignTokens.Colors.textPrimary.opacity(finalOpacity))
                            .multilineTextAlignment(.center)
                            .position(x: lx, y: ly)
                    }
                }

                // Fixed top-center amber indicator needle + crisp active readout (`1×` + `24mm`)
                VStack(spacing: 3) {
                    Capsule()
                        .fill(DesignTokens.Colors.accentActive)
                        .frame(width: 2.5, height: 22)

                    Text(formattedZoom(state.zoomFactor))
                        .font(DesignTokens.Typography.zoomScrubTip)
                        .foregroundColor(DesignTokens.Colors.accentActive)
                        .padding(.top, 2)

                    Text("\(Int((state.zoomFactor * 24.0).rounded()))mm")
                        .font(DesignTokens.Typography.miSans(size: 10.5, weight: .medium, monospacedDigits: true))
                        .foregroundColor(DesignTokens.Colors.accentActive.opacity(0.92))
                }
                .padding(.top, 22)
            }
            .frame(width: fullWidth, height: dialHeight)
            .clipped()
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
                        let deltaLog = Double(-value.translation.width / 230.0) * (logMax - logMin)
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
        .frame(height: dialHeight)
    }

    private func formattedZoom(_ z: CGFloat) -> String {
        let roundedInt = z.rounded()
        if abs(z - roundedInt) < 0.05 {
            return "\(Int(roundedInt))×"
        }
        return String(format: "%.1f×", z)
    }
}
