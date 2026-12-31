import SwiftUI

/// Horizontally scrollable HyperOS/MIUI Camera mode selector with centered active yellow indicator.
public struct ModeCarousel: View {
    @ObservedObject var state: CameraState

    public init(state: CameraState) {
        self.state = state
    }

    public var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 22) {
                    Spacer(minLength: 110)

                    ForEach(CameraMode.allCases) { item in
                        let isSelected = (item == state.mode)
                        Button(action: { state.selectMode(item) }) {
                            VStack(spacing: 4) {
                                Text(item.rawValue)
                                    .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                                    .foregroundColor(isSelected ? CamTheme.accentYellow : CamTheme.textSecondary)
                                    .lineLimit(1)
                                    .fixedSize()

                                Circle()
                                    .fill(isSelected ? CamTheme.accentYellow : Color.clear)
                                    .frame(width: 4, height: 4)
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(item)
                    }

                    Spacer(minLength: 110)
                }
            }
            .frame(height: 38)
            .onAppear {
                proxy.scrollTo(state.mode, anchor: .center)
            }
            .onChange(of: state.mode) { newMode in
                withAnimation(CamTheme.quickAnimation) {
                    proxy.scrollTo(newMode, anchor: .center)
                }
            }
        }
        .opacity(state.isRecording ? 0.35 : 1.0)
        .allowsHitTesting(!state.isRecording)
    }
}
