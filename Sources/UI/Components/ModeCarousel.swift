import SwiftUI

/// Authentic HyperOS 2 `ModeSelectView` (`f8e.xml` + `mode_select_item.xml`):
/// - `14pt` labels (`@dimen/dcp = 14.0sp`), `#FFCE16` active bold, `#C0FFFFFF` inactive medium.
/// - Zero yellow dot underneath (authentic HyperOS 2 clean text bar).
/// - `SideFadingLayout` horizontal edge fade mask so labels fade smoothly at left/right edges.
/// - Subtle `drag_indicator_bar` above for opening the More Modes grid panel.
public struct ModeCarousel: View {
    @ObservedObject var state: CameraState
    let onOpenMoreModes: () -> Void

    public init(state: CameraState, onOpenMoreModes: @escaping () -> Void = {}) {
        self.state = state
        self.onOpenMoreModes = onOpenMoreModes
    }

    public var body: some View {
        VStack(spacing: 2) {
            // Subtle HyperOS drag_indicator_bar (25x3pt) to swipe/tap open More Modes
            Button(action: onOpenMoreModes) {
                Capsule()
                    .fill(Color.white.opacity(0.28))
                    .frame(width: 24, height: 3)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("More camera modes")

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 24) {
                        Spacer(minLength: 140)

                        ForEach(CameraMode.allCases) { item in
                            let isSelected = (item == state.mode)
                            Button(action: { state.selectMode(item) }) {
                                Text(item.rawValue)
                                    .font(.system(size: 14, weight: isSelected ? .semibold : .medium))
                                    .foregroundColor(isSelected ? CamTheme.accentYellow : CamTheme.textSecondary)
                                    .lineLimit(1)
                                    .fixedSize()
                                    .padding(.vertical, 6)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .id(item)
                        }

                        Spacer(minLength: 140)
                    }
                }
                .frame(height: 36)
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .black, location: 0.10),
                            .init(color: .black, location: 0.90),
                            .init(color: .clear, location: 1.0)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .onAppear {
                    proxy.scrollTo(state.mode, anchor: .center)
                }
                .onChange(of: state.mode) { newMode in
                    withAnimation(CamTheme.quickAnimation) {
                        proxy.scrollTo(newMode, anchor: .center)
                    }
                }
            }
        }
        .opacity(state.isRecording ? 0.30 : 1.0)
        .allowsHitTesting(!state.isRecording)
    }
}
