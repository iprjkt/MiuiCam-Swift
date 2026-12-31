import SwiftUI

/// Strict 1:1 HyperOS 2 frameless Pro Mode strip (`layout/f7k.xml` + `layout/f7r.xml`):
/// - Optional left `36x36pt` Reset button (`dimen/cbi`, `cam_pro_reset` `ic_beauty_out_reset_new.xml`)
/// - Frameless horizontal columns (`WB`, `F`, `S`, `ISO`, `EV`):
///   MiSans `13pt` value (`dimen/e8z`) + `8.5pt` `"A"` auto tag above MiSans `11pt` key (`dimen/e8x`)
/// - Inline MIUIX `16pt` squircle tick ruler tray (`DesignTokens.Motion.controlToggle`)
public struct ProControlsBar: View {
    @ObservedObject var state: CameraState

    public init(state: CameraState) {
        self.state = state
    }

    private var hasAnyManualOverride: Bool {
        ProControlField.allCases.contains { $0.isManual(for: state.proParams) }
    }

    public var body: some View {
        VStack(spacing: 6) {
            if let field = state.selectedProControl {
                parameterDialTray(for: field)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            HStack(spacing: 4) {
                if hasAnyManualOverride {
                    Button(action: resetAllPro) {
                        ZStack {
                            Circle()
                                .fill(DesignTokens.Colors.operationFill12)
                                .frame(
                                    width: DesignTokens.ProBar.resetButtonSize,
                                    height: DesignTokens.ProBar.resetButtonSize
                                )
                            CamVectorIcon(
                                DesignTokens.Icons.proReset,
                                size: 22,
                                color: DesignTokens.Colors.textPrimary
                            )
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, DesignTokens.ProBar.resetButtonLeading)
                    .accessibilityLabel("Reset all Pro parameters")
                }

                ForEach(ProControlField.allCases) { field in
                    let isSelected = (state.selectedProControl == field)
                    let isManual = field.isManual(for: state.proParams)
                    Button(action: {
                        withAnimation(DesignTokens.Motion.controlToggle) {
                            state.selectedProControl = isSelected ? nil : field
                        }
                    }) {
                        VStack(spacing: 3) {
                            HStack(spacing: 1) {
                                if !isManual && field != .exposureBias {
                                    Text("A")
                                        .font(DesignTokens.Typography.proAutoTag)
                                        .foregroundColor(
                                            isSelected
                                                ? DesignTokens.Colors.accentYellow
                                                : DesignTokens.Colors.textMuted48
                                        )
                                        .baselineOffset(3)
                                }
                                Text(field.formattedValue(for: state.proParams))
                                    .font(DesignTokens.Typography.proValue)
                                    .foregroundColor(
                                        isSelected
                                            ? DesignTokens.Colors.accentYellow
                                            : (isManual ? DesignTokens.Colors.textPrimary : DesignTokens.Colors.textMuted48)
                                    )
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }

                            Text(field.title)
                                .font(DesignTokens.Typography.proKey)
                                .foregroundColor(
                                    isSelected || isManual
                                        ? DesignTokens.Colors.accentYellow
                                        : DesignTokens.Colors.textMuted48
                                )
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, DesignTokens.ProBar.itemVerticalInset)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, DesignTokens.ProBar.itemTopMargin)
            .padding(.horizontal, 10)
        }
        .padding(.bottom, 2)
    }

    private func resetAllPro() {
        state.updateProParameters { p in
            p.whiteBalanceKelvin = nil
            p.focusPosition = nil
            p.shutterSeconds = nil
            p.iso = nil
            p.exposureBiasEV = 0.0
        }
        state.showTransientBanner("Pro Reset to Auto")
    }

    // MARK: - Inline HyperOS Ruler Tray

    private func parameterDialTray(for field: ProControlField) -> some View {
        VStack(spacing: 6) {
            HStack {
                Button(action: { state.resetSelectedProControl() }) {
                    Text(field == .exposureBias ? "0.0" : "Auto")
                        .font(DesignTokens.Typography.miSans(size: 11.5, weight: .semibold))
                        .foregroundColor(
                            field.isManual(for: state.proParams)
                                ? DesignTokens.Colors.textPrimary
                                : DesignTokens.Colors.accentYellow
                        )
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(DesignTokens.Colors.operationFill12))
                }
                .buttonStyle(.plain)

                Spacer()

                Text("\(field.title)  \(field.formattedValue(for: state.proParams))")
                    .font(DesignTokens.Typography.miSans(size: 12.5, weight: .semibold, monospacedDigits: true))
                    .foregroundColor(DesignTokens.Colors.accentYellow)

                Spacer()

                Button(action: {
                    withAnimation(DesignTokens.Motion.controlToggle) {
                        state.selectedProControl = nil
                    }
                }) {
                    CamVectorIcon(
                        DesignTokens.Icons.menuChevron,
                        size: 20,
                        color: DesignTokens.Colors.modeInactiveText
                    )
                    .frame(width: 28, height: 24)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)

            dialSlider(for: field)
                .padding(.horizontal, 14)
        }
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.ProBar.rulerTrayCornerRadius, style: .continuous)
                .fill(DesignTokens.Colors.proTrayScrim)
        )
        .padding(.horizontal, 12)
    }

    @ViewBuilder
    private func dialSlider(for field: ProControlField) -> some View {
        switch field {
        case .whiteBalance:
            let stops = ProCameraParameters.wbStops
            let idxBinding = Binding<Double>(
                get: {
                    guard let k = state.proParams.whiteBalanceKelvin,
                          let i = stops.firstIndex(of: k) else {
                        return Double(stops.count / 2)
                    }
                    return Double(i)
                },
                set: { newVal in
                    let i = min(max(Int(newVal.rounded()), 0), stops.count - 1)
                    state.updateProParameters { $0.whiteBalanceKelvin = stops[i] }
                }
            )
            ProRulerSlider(value: idxBinding, range: 0...Double(stops.count - 1), step: 1, ticks: 25)

        case .focus:
            let focusBinding = Binding<Double>(
                get: { state.proParams.focusPosition ?? 0.5 },
                set: { newVal in
                    state.updateProParameters { $0.focusPosition = newVal }
                }
            )
            ProRulerSlider(value: focusBinding, range: 0.0...1.0, step: 0.02, ticks: 25)

        case .shutter:
            let stops = ProCameraParameters.shutterStops
            let idxBinding = Binding<Double>(
                get: {
                    guard let s = state.proParams.shutterSeconds else { return 6.0 }
                    let nearest = stops.enumerated().min(by: { abs($0.element - s) < abs($1.element - s) })?.offset ?? 6
                    return Double(nearest)
                },
                set: { newVal in
                    let i = min(max(Int(newVal.rounded()), 0), stops.count - 1)
                    state.updateProParameters { $0.shutterSeconds = stops[i] }
                }
            )
            ProRulerSlider(value: idxBinding, range: 0...Double(stops.count - 1), step: 1, ticks: 18)

        case .iso:
            let stops = ProCameraParameters.isoStops
            let idxBinding = Binding<Double>(
                get: {
                    guard let iso = state.proParams.iso,
                          let i = stops.firstIndex(of: iso) else { return 1.0 }
                    return Double(i)
                },
                set: { newVal in
                    let i = min(max(Int(newVal.rounded()), 0), stops.count - 1)
                    state.updateProParameters { $0.iso = stops[i] }
                }
            )
            ProRulerSlider(value: idxBinding, range: 0...Double(stops.count - 1), step: 1, ticks: stops.count)

        case .exposureBias:
            let evBinding = Binding<Double>(
                get: { state.proParams.exposureBiasEV },
                set: { newVal in
                    let quantized = (newVal * 3.0).rounded() / 3.0
                    state.updateProParameters { $0.exposureBiasEV = quantized }
                }
            )
            ProRulerSlider(value: evBinding, range: -4.0...4.0, step: 1.0 / 3.0, ticks: 25)
        }
    }
}

/// GPU-lightweight HyperOS horizontal tick ruler.
private struct ProRulerSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let ticks: Int

    var body: some View {
        VStack(spacing: 2) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(0..<max(ticks, 5), id: \.self) { i in
                    let isMajor = (i % 4 == 0)
                    Rectangle()
                        .fill(isMajor ? DesignTokens.Colors.textPrimary.opacity(0.70) : DesignTokens.Colors.scaleTickMinor)
                        .frame(width: isMajor ? 1.2 : 0.8, height: isMajor ? 11 : 5)
                    if i < ticks - 1 {
                        Spacer(minLength: 0)
                    }
                }
            }
            .frame(height: 12)

            Slider(value: $value, in: range, step: step)
                .tint(DesignTokens.Colors.accentYellow)
        }
    }
}
