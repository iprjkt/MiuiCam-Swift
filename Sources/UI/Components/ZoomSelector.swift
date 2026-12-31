import SwiftUI

/// Authentic HyperOS 2 `ZoomRatioToggleView2`:
/// Floating `#3D000000` capsule (`height: 36pt`) with elevated `#FFCE16` active circle,
/// compact white inactive numerals, and continuous horizontal drag scrubbing.
public struct ZoomSelector: View {
    @ObservedObject var state: CameraState
    @State private var isScrubbing: Bool = false
    @State private var dragStartZoom: CGFloat = 1.0

    public init(state: CameraState) {
        self.state = state
    }

    public var body: some View {
        let presets = state.activeZoomPresets
        VStack(spacing: 6) {
            if isScrubbing {
                Text(String(format: "%.1fx", state.zoomFactor))
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundColor(CamTheme.accentYellow)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(CamTheme.capsuleDark)
                    .clipShape(Capsule())
                    .transition(.opacity)
            }

            HStack(spacing: 4) {
                ForEach(presets, id: \.self) { preset in
                    let isSelected = isPresetActive(preset, in: presets)
                    Button(action: {
                        withAnimation(CamTheme.quickAnimation) {
                            state.setZoom(preset)
                        }
                    }) {
                        Text(labelForPreset(preset, isSelected: isSelected))
                            .font(.system(size: isSelected ? 11.5 : 11.0, weight: isSelected ? .bold : .semibold))
                            .foregroundColor(isSelected ? CamTheme.accentYellow : CamTheme.textPrimary.opacity(0.90))
                            .frame(width: isSelected ? 32 : 28, height: isSelected ? 32 : 28)
                            .background(
                                Circle()
                                    .fill(isSelected ? Color.black.opacity(0.42) : Color.clear)
                            )
                            .overlay(
                                Circle()
                                    .stroke(isSelected ? Color.white.opacity(0.28) : Color.clear, lineWidth: 0.75)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
            .frame(height: 36)
            .background(CamTheme.zoomCapsuleBg)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(CamTheme.zoomCapsuleStroke, lineWidth: 0.6))
            .gesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { value in
                        if !isScrubbing {
                            isScrubbing = true
                            dragStartZoom = state.zoomFactor
                        }
                        let delta = value.translation.width / 42.0
                        state.setZoom(dragStartZoom + delta)
                    }
                    .onEnded { _ in
                        withAnimation(CamTheme.quickAnimation) {
                            isScrubbing = false
                        }
                    }
            )
        }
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
