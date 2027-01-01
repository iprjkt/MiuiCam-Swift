import SwiftUI
import UIKit

/// Collapsed Zoom Preset Pill (`code.json` overlays.whenZoomCollapsed.bottomCenter):
/// - `surfaceFloating` capsule (`rgba(25,25,25,0.55)`), zero borders around numbers
/// - Active text in `#FFC107` formatted `{value}×`; inactive text in `#FFFFFF` formatted `{value}`
/// - Tap preset for immediate spring zoom
/// - Long press (0.2s) + horizontal drag expands into `ZoomArcDial` with logarithmic 1x..20x mapping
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
            LongPressGesture(minimumDuration: 0.2)
                .sequenced(before: DragGesture(minimumDistance: 0))
                .onChanged { value in
                    switch value {
                    case .first(true):
                        beginArcDrag()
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
                    isLongDragging = false
                    state.scheduleZoomAutoCollapse(delay: 1.0)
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

        // Logarithmic horizontal drag mapping (full 20x span across ~280pt)
        let logMin = log(Double(minZ))
        let logMax = log(Double(maxZ))
        let startLog = log(Double(max(minZ, dragStartZoom)))
        let deltaLog = Double(translationX / 260.0) * (logMax - logMin)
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
/// - Anchored at bottom-center of viewfinder above mode carousel
/// - Semi-circle translucent `surfaceFloating` arc rendered via SwiftUI `Canvas`
/// - Top-center `#FFC107` vertical indicator tick + `{currentZoom}×` label below
/// - Logarithmic major & minor ticks supporting up to **20×** (Photo) / **6×** (Video)
/// - Interactive horizontal drag with light integer-mark haptics & 1.0s auto-collapse
public struct ZoomArcDial: View {
    @ObservedObject var state: CameraState
    @State private var dragStartZoom: CGFloat? = nil
    @State private var lastCrossedInt: Int = 1

    public init(state: CameraState) {
        self.state = state
    }

    private let dialWidth: CGFloat = 340
    private let dialHeight: CGFloat = 112
    private let arcRadius: CGFloat = 210
    private let maxHalfAngleDeg: Double = 36.0

    public var body: some View {
        let minZ = max(1.0, state.capabilities.minZoom)
        let maxZ = max(minZ + 0.1, state.maxAllowedZoom)
        let majors = state.zoomArcMajorMarks

        ZStack(alignment: .bottom) {
            Canvas { context, size in
                let center = CGPoint(x: size.width * 0.5, y: arcRadius + 16)

                // Semi-circle translucent arc backdrop
                var arcPath = Path()
                arcPath.addArc(
                    center: center,
                    radius: arcRadius,
                    startAngle: .degrees(-90 - 52),
                    endAngle: .degrees(-90 + 52),
                    clockwise: false
                )
                arcPath.addLine(to: center)
                arcPath.closeSubpath()
                context.fill(arcPath, with: .color(DesignTokens.Colors.surfaceFloating))

                // Subtle outer arc hairline
                var rimPath = Path()
                rimPath.addArc(
                    center: center,
                    radius: arcRadius,
                    startAngle: .degrees(-90 - 52),
                    endAngle: .degrees(-90 + 52),
                    clockwise: false
                )
                context.stroke(rimPath, with: .color(DesignTokens.Colors.hairlineWhite15), lineWidth: 0.75)

                let logMin = log(Double(minZ))
                let logMax = log(Double(maxZ))
                let curNorm = (log(Double(max(minZ, min(maxZ, state.zoomFactor)))) - logMin) / max(0.001, logMax - logMin)

                // Draw minor ticks across logarithmic scale
                let minorCount = 48
                for i in 0...minorCount {
                    let frac = Double(i) / Double(minorCount)
                    let deg = (frac - curNorm) * (maxHalfAngleDeg * 2.0)
                    guard abs(deg) <= 44.0 else { continue }
                    let rad = (deg - 90.0) * Double.pi / 180.0
                    let rOuter = arcRadius - 10.0
                    let rInner = arcRadius - 18.0
                    var tick = Path()
                    tick.move(to: CGPoint(x: center.x + CGFloat(cos(rad)) * rOuter,
                                          y: center.y + CGFloat(sin(rad)) * rOuter))
                    tick.addLine(to: CGPoint(x: center.x + CGFloat(cos(rad)) * rInner,
                                             y: center.y + CGFloat(sin(rad)) * rInner))
                    let edgeFade = max(0.15, 1.0 - abs(deg) / 46.0)
                    context.stroke(tick, with: .color(DesignTokens.Colors.scaleTickMinor.opacity(edgeFade)), lineWidth: 1.0)
                }

                // Draw major marks + numeric labels
                for mark in majors {
                    let norm = (log(Double(mark)) - logMin) / max(0.001, logMax - logMin)
                    let deg = (norm - curNorm) * (maxHalfAngleDeg * 2.0)
                    guard abs(deg) <= 42.0 else { continue }
                    let rad = (deg - 90.0) * Double.pi / 180.0
                    let rOuter = arcRadius - 8.0
                    let rInner = arcRadius - 22.0
                    var tick = Path()
                    tick.move(to: CGPoint(x: center.x + CGFloat(cos(rad)) * rOuter,
                                          y: center.y + CGFloat(sin(rad)) * rOuter))
                    tick.addLine(to: CGPoint(x: center.x + CGFloat(cos(rad)) * rInner,
                                             y: center.y + CGFloat(sin(rad)) * rInner))
                    let edgeFade = max(0.2, 1.0 - abs(deg) / 45.0)
                    context.stroke(tick, with: .color(DesignTokens.Colors.textPrimary.opacity(edgeFade)), lineWidth: 1.6)

                    let rLabel = arcRadius - 35.0
                    let pt = CGPoint(x: center.x + CGFloat(cos(rad)) * rLabel,
                                     y: center.y + CGFloat(sin(rad)) * rLabel)
                    let txt = Text("\(Int(mark))")
                        .font(DesignTokens.Typography.miSans(size: 11, weight: .semibold, monospacedDigits: true))
                        .foregroundColor(DesignTokens.Colors.textPrimary.opacity(edgeFade))
                    context.draw(txt, at: pt, anchor: .center)
                }
            }
            .frame(width: dialWidth, height: dialHeight)
            .clipped()

            // Fixed top-center active yellow tick + live readout below
            VStack(spacing: 4) {
                Capsule()
                    .fill(DesignTokens.Colors.accentActive)
                    .frame(width: 2.5, height: 18)

                Text(formattedZoom(state.zoomFactor))
                    .font(DesignTokens.Typography.zoomScrubTip)
                    .foregroundColor(DesignTokens.Colors.accentActive)
            }
            .padding(.bottom, 14)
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
                    let logMin = log(Double(minZ))
                    let logMax = log(Double(maxZ))
                    let startLog = log(Double(max(minZ, base)))
                    // Dragging left increases zoom (dial rotates counter-clockwise under center needle)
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

    private func formattedZoom(_ z: CGFloat) -> String {
        let roundedInt = z.rounded()
        if abs(z - roundedInt) < 0.05 {
            return "\(Int(roundedInt))×"
        }
        return String(format: "%.1f×", z)
    }
}
