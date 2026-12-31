import SwiftUI

/// Pro Mode manual parameter strip (`WB`, `F`, `S`, `ISO`, `EV`) + interactive horizontal dial slider.
public struct ProControlsBar: View {
    @ObservedObject var state: CameraState

    public init(state: CameraState) {
        self.state = state
    }

    public var body: some View {
        VStack(spacing: 8) {
            if let field = state.selectedProControl {
                parameterDialTray(for: field)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            HStack(spacing: 6) {
                ForEach(ProControlField.allCases) { field in
                    let isSelected = (state.selectedProControl == field)
                    let isManual = field.isManual(for: state.proParams)
                    Button(action: {
                        withAnimation(CamTheme.quickAnimation) {
                            state.selectedProControl = isSelected ? nil : field
                        }
                    }) {
                        VStack(spacing: 2) {
                            Text(field.title)
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundColor(isSelected ? CamTheme.accentYellow : CamTheme.textMuted)
                            Text(field.formattedValue(for: state.proParams))
                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                .foregroundColor(isSelected || isManual ? CamTheme.accentYellow : CamTheme.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(isSelected ? CamTheme.pillHighlight : CamTheme.capsuleDark)
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(isSelected ? CamTheme.accentYellow : CamTheme.hairline, lineWidth: 0.8)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
        }
        .padding(.bottom, 4)
    }

    // MARK: - Inline Ruler / Slider Tray

    private func parameterDialTray(for field: ProControlField) -> some View {
        VStack(spacing: 6) {
            HStack {
                Button(action: { state.resetSelectedProControl() }) {
                    Text(field == .exposureBias ? "0.0" : "Auto")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(field.isManual(for: state.proParams) ? CamTheme.textPrimary : CamTheme.accentYellow)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(CamTheme.capsuleDark)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(CamTheme.hairline, lineWidth: 0.8))
                }
                .buttonStyle(.plain)

                Spacer()

                Text("\(field.title)  \(field.formattedValue(for: state.proParams))")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(CamTheme.accentYellow)

                Spacer()

                Button(action: {
                    withAnimation(CamTheme.quickAnimation) {
                        state.selectedProControl = nil
                    }
                }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(CamTheme.textSecondary)
                        .frame(width: 28, height: 24)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)

            dialSlider(for: field)
                .padding(.horizontal, 14)
        }
        .padding(.vertical, 8)
        .background(CamTheme.panelScrim)
        .cornerRadius(12)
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
            ProRulerSlider(value: idxBinding, range: 0...Double(stops.count - 1), step: 1, ticks: 21)

        case .focus:
            let focusBinding = Binding<Double>(
                get: { state.proParams.focusPosition ?? 0.5 },
                set: { newVal in
                    state.updateProParameters { $0.focusPosition = newVal }
                }
            )
            ProRulerSlider(value: focusBinding, range: 0.0...1.0, step: 0.02, ticks: 21)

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

/// GPU-lightweight MIUI-style horizontal tick ruler with yellow indicator needle.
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
                        .fill(isMajor ? CamTheme.textSecondary : CamTheme.textMuted)
                        .frame(width: 1, height: isMajor ? 10 : 5)
                    if i < ticks - 1 {
                        Spacer(minLength: 0)
                    }
                }
            }
            .frame(height: 12)

            Slider(value: $value, in: range, step: step)
                .tint(CamTheme.accentYellow)
        }
    }
}
