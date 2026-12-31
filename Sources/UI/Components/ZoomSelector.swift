import SwiftUI
import UIKit

/// Strict 1:1 HyperOS 2 `ZoomRatioToggleView2` (`layout/fan.xml` + `dimens.xml` `ev1..evc`):
/// - Dark translucent `#3D000000` capsule (`height: 36pt`) with `1pt` `#1FFFFFFF` hairline stroke.
/// - Snappy `matchedGeometryEffect` active circle (`32pt`, `DesignTokens.Motion.zoomSnap` 0.15s/0.90).
/// - MiSans tabular numerals (`13pt` active `#FFCE16`, `12pt` inactive `#FFFFFF`).
/// - Continuous horizontal drag scrubbing with floating `14.5pt` MiSans zoom tip + haptic preset clicks.
public struct ZoomSelector: View {
    @ObservedObject var state: CameraState
    @Namespace private var zoomNamespace
    @State private var isScrubbing: Bool = false
    @State private var dragStartZoom: CGFloat = 1.0
    @State private var lastHapticPreset: CGFloat = 1.0

    public init(state: CameraState) {
        self.state = state
    }

    public var body: some View {
        let presets = state.activeZoomPresets
        VStack(spacing: 6) {
            if isScrubbing {
                Text(String(format: "%.1fx", state.zoomFactor))
                    .font(DesignTokens.Typography.zoomScrubTip)
                    .foregroundColor(DesignTokens.Colors.accentYellow)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(DesignTokens.Colors.capsuleTipBackground)
                    )
                    .transition(.opacity)
            }

            HStack(spacing: DesignTokens.ZoomPill.itemSpacing) {
                ForEach(presets, id: \.self) { preset in
                    let isSelected = isPresetActive(preset, in: presets)
                    Button(action: {
                        triggerSelectionHaptic()
                        withAnimation(DesignTokens.Motion.zoomSnap) {
                            state.setZoom(preset)
                        }
                    }) {
                        ZStack {
                            if isSelected {
                                Circle()
                                    .fill(DesignTokens.Colors.zoomActiveCircleFill)
                                    .overlay(
                                        Circle()
                                            .stroke(DesignTokens.Colors.hairlineWhite20, lineWidth: 0.75)
                                    )
                                    .frame(
                                        width: DesignTokens.ZoomPill.activeCircleDiameter,
                                        height: DesignTokens.ZoomPill.activeCircleDiameter
                                    )
                                    .matchedGeometryEffect(id: "activeZoomCircle", in: zoomNamespace)
                            }

                            Text(labelForPreset(preset, isSelected: isSelected))
                                .font(isSelected ? DesignTokens.Typography.zoomActive : DesignTokens.Typography.zoomInactive)
                                .foregroundColor(
                                    isSelected
                                        ? DesignTokens.Colors.accentYellow
                                        : DesignTokens.Colors.zoomDigitNormal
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
                Capsule()
                    .fill(DesignTokens.Colors.zoomCapsuleBackground)
            )
            .overlay(
                Capsule()
                    .stroke(
                        DesignTokens.Colors.operationFill12,
                        lineWidth: DesignTokens.ZoomPill.strokeWidth
                    )
            )
            .gesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { value in
                        if !isScrubbing {
                            isScrubbing = true
                            dragStartZoom = state.zoomFactor
                            lastHapticPreset = nearestPreset(to: state.zoomFactor, in: presets)
                        }
                        let delta = value.translation.width / 42.0
                        let nextZoom = dragStartZoom + delta
                        state.setZoom(nextZoom)
                        let crossed = nearestPreset(to: state.zoomFactor, in: presets)
                        if abs(crossed - lastHapticPreset) > 0.01 {
                            lastHapticPreset = crossed
                            triggerSelectionHaptic()
                        }
                    }
                    .onEnded { _ in
                        withAnimation(DesignTokens.Motion.zoomSnap) {
                            isScrubbing = false
                        }
                    }
            )
        }
        .frame(minHeight: DesignTokens.ZoomPill.containerHeight, alignment: .bottom)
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
            return isSelected ? "\(Int(roundedInt))x" : "\(Int(roundedInt))"
        }
        return isSelected ? String(format: "%.1fx", val) : String(format: "%.1f", val)
    }

    private func triggerSelectionHaptic() {
        let gen = UISelectionFeedbackGenerator()
        gen.selectionChanged()
    }
}
