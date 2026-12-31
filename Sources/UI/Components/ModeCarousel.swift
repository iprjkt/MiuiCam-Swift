import SwiftUI

/// Strict 1:1 HyperOS 2 `ModeSelectView` (`layout/f8e.xml` + `layout/mode_select_item.xml`):
/// - MiSans `14pt` (`dimen/dcp = 14.0sp`), `28pt` spacing (`dimen/dcu`), `35pt` row height (`dimen/dcm`).
/// - Active mode in `#FFCE16` (`color/main_yellow`), inactive in `#C0FFFFFF` (`color/mm_mode_item_name_color`),
///   subtle `#3D000000` drop shadow (`color/alpha24_black`), zero dot underneath.
/// - `SideFadingLayout` horizontal edge alpha fade mask + `25x3pt` `drag_indicator_bar` with swipe-up support.
public struct ModeCarousel: View {
    @ObservedObject var state: CameraState
    let onOpenMoreModes: () -> Void

    public init(state: CameraState, onOpenMoreModes: @escaping () -> Void = {}) {
        self.state = state
        self.onOpenMoreModes = onOpenMoreModes
    }

    public var body: some View {
        VStack(spacing: 0) {
            // HyperOS drag_indicator_bar (ref: layout/f8e.xml dimen/df7 = 25dp)
            Button(action: onOpenMoreModes) {
                Capsule()
                    .fill(DesignTokens.Colors.handleWhite30)
                    .frame(
                        width: DesignTokens.ModeBar.dragBarWidth,
                        height: DesignTokens.ModeBar.dragBarHeight
                    )
                    .frame(width: 64, height: DesignTokens.ModeBar.dragBarHitHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("More camera modes")

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DesignTokens.ModeBar.itemSpacing) {
                        Spacer(minLength: 145)

                        ForEach(CameraMode.allCases) { item in
                            let isSelected = (item == state.mode)
                            Button(action: { state.selectMode(item) }) {
                                Text(item.rawValue)
                                    .font(isSelected ? DesignTokens.Typography.modeActive : DesignTokens.Typography.modeInactive)
                                    .foregroundColor(
                                        isSelected
                                            ? DesignTokens.Colors.accentYellow
                                            : DesignTokens.Colors.modeInactiveText
                                    )
                                    .shadow(color: DesignTokens.Colors.zoomCapsuleBackground, radius: 1, x: 0, y: 0.5)
                                    .lineLimit(1)
                                    .fixedSize()
                                    .frame(height: DesignTokens.ModeBar.rowHeight)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .id(item)
                        }

                        Spacer(minLength: 145)
                    }
                }
                .frame(height: DesignTokens.ModeBar.rowHeight)
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .black, location: 0.11),
                            .init(color: .black, location: 0.89),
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
                    withAnimation(DesignTokens.Motion.settling) {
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
