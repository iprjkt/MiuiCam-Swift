import SwiftUI

/// Floating zoom preset pill (`1x`, `2x`, `3x` on tanzanite; adapts dynamically if backend adds `0.6x`).
public struct ZoomSelector: View {
    @ObservedObject var state: CameraState

    public init(state: CameraState) {
        self.state = state
    }

    public var body: some View {
        let presets = state.activeZoomPresets
        HStack(spacing: 6) {
            ForEach(presets, id: \.self) { preset in
                let isSelected = isPresetActive(preset, in: presets)
                Button(action: {
                    withAnimation(CamTheme.quickAnimation) {
                        state.setZoom(preset)
                    }
                }) {
                    Text(labelForPreset(preset, isSelected: isSelected))
                        .font(.system(size: isSelected ? 11.5 : 11.0, weight: isSelected ? .bold : .semibold))
                        .foregroundColor(isSelected ? CamTheme.accentYellow : CamTheme.textPrimary)
                        .frame(width: isSelected ? 34 : 28, height: isSelected ? 34 : 28)
                        .background(isSelected ? CamTheme.pillHighlight : Color.clear)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .stroke(isSelected ? CamTheme.accentYellow.opacity(0.65) : Color.clear, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(CamTheme.capsuleDark)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(CamTheme.hairline, lineWidth: 0.75))
    }

    private func isPresetActive(_ preset: CGFloat, in presets: [CGFloat]) -> Bool {
        guard let nearest = presets.min(by: { abs($0 - state.zoomFactor) < abs($1 - state.zoomFactor) }) else {
            return false
        }
        return abs(nearest - preset) < 0.001
    }

    private func labelForPreset(_ preset: CGFloat, isSelected: Bool) -> String {
        let val = isSelected ? state.zoomFactor : preset
        let roundedInt = val.rounded()
        if abs(val - roundedInt) < 0.05 {
            return isSelected ? "\(Int(roundedInt))x" : "\(Int(roundedInt))"
        }
        return isSelected ? String(format: "%.1fx", val) : String(format: "%.1f", val)
    }
}
