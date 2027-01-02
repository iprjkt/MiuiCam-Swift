import SwiftUI

/// HyperOS Camera v1.1.0 Mode Carousel:
/// - Items: `Ultra HD`, `Video`, `Photo`, `Portrait`, `Night` (plus active More mode if selected)
/// - Short white horizontal bar indicator (`#FFFFFF`) above centered active item
/// - Active text `#FFC107`, inactive text `#FFFFFF` (`MiSans`)
/// - Smooth horizontal spring centering `.spring(response: 0.35, dampingFraction: 0.85)`
public struct ModeCarousel: View {
    @ObservedObject var state: CameraState
    let onOpenMoreModes: () -> Void

    public init(state: CameraState, onOpenMoreModes: @escaping () -> Void = {}) {
        self.state = state
        self.onOpenMoreModes = onOpenMoreModes
    }

    public var body: some View {
        VStack(spacing: 6) {
            Button(action: onOpenMoreModes) {
                Capsule()
                    .fill(DesignTokens.Colors.textPrimary.opacity(0.85))
                    .frame(
                        width: DesignTokens.ModeBar.activeBarWidth,
                        height: DesignTokens.ModeBar.activeBarHeight
                    )
                    .frame(width: 56, height: 10)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open more camera modes")

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DesignTokens.ModeBar.itemSpacing) {
                        Spacer(minLength: 140)

                        ForEach(state.visibleCarouselModes) { item in
                            let isSelected = (item == state.mode)
                            Button(action: { state.selectMode(item) }) {
                                Text(item.rawValue)
                                    .font(isSelected ? DesignTokens.Typography.modeActive : DesignTokens.Typography.modeInactive)
                                    .foregroundColor(
                                        isSelected
                                            ? DesignTokens.Colors.accentActive
                                            : DesignTokens.Colors.textPrimary
                                    )
                                    .shadow(color: Color.black.opacity(state.usesTranslucentBottomChrome ? 0.55 : 0.0), radius: 2, x: 0, y: 1)
                                    .lineLimit(1)
                                    .fixedSize()
                                    .frame(height: DesignTokens.ModeBar.rowHeight)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .id(item)
                        }

                        Spacer(minLength: 140)
                    }
                }
                .frame(height: DesignTokens.ModeBar.rowHeight)
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .black, location: 0.12),
                            .init(color: .black, location: 0.88),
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
                    withAnimation(DesignTokens.Motion.aspectRatioMorph) {
                        proxy.scrollTo(newMode, anchor: .center)
                    }
                }
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 24)
                .onEnded { value in
                    if value.translation.height < -28 && abs(value.translation.height) > abs(value.translation.width) {
                        onOpenMoreModes()
                    }
                }
        )
        .opacity(state.isRecording ? 0.30 : 1.0)
        .allowsHitTesting(!state.isRecording)
    }
}
