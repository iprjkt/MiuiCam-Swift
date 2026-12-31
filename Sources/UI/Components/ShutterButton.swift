import SwiftUI

/// Strict 1:1 HyperOS 2 Bottom Capture Dock (`layout/f4p.xml` + `dimens.xml` `bpu..bqz`):
/// - Left: `66pt` container / `54pt` circular gallery thumbnail (`dimen/bqz`, `dimen/bpu`, `cam_gallery` vector)
/// - Center: `93pt` `CameraSnapView` (`dimen/bqn`), `74pt` ring (`4pt` stroke `dimen/bqm`), `61.8pt` Photo disc
///   (`dimen/bqf`), `58.4pt` Video red disc (`dimen/bqk`, `#FB2020`), `25.5pt` stop squircle (`dimen/bqd`, `6pt` radius)
/// - Right: `54pt` circular flip button (`dimen/bpz`, `#1FFFFFFF` fill, `cam_flip` `ic_vector_picker_cv.xml`)
/// Zero SF Symbols; snappy `DesignTokens.Motion.shutterPress` & `controlToggle` springs.
public struct ShutterButton: View {
    @ObservedObject var state: CameraState
    @State private var isPressed: Bool = false

    public init(state: CameraState) {
        self.state = state
    }

    public var body: some View {
        HStack(alignment: .center) {
            leftAccessory
                .frame(
                    width: DesignTokens.BottomDock.thumbnailOuterContainer,
                    height: DesignTokens.BottomDock.thumbnailOuterContainer
                )

            Spacer()

            shutterCore
                .frame(
                    width: DesignTokens.BottomDock.shutterContainerSize,
                    height: DesignTokens.BottomDock.shutterContainerSize
                )

            Spacer()

            rightAccessory
                .frame(
                    width: DesignTokens.BottomDock.thumbnailOuterContainer,
                    height: DesignTokens.BottomDock.thumbnailOuterContainer
                )
        }
        .padding(.horizontal, DesignTokens.BottomDock.horizontalPadding)
        .frame(height: DesignTokens.BottomDock.shutterContainerSize)
    }

    // MARK: - Center Concentric Shutter (`CameraSnapView`)

    private var shutterCore: some View {
        Button(action: { state.handleShutterPressed() }) {
            ZStack {
                Circle()
                    .stroke(
                        state.mode == .pro
                            ? DesignTokens.Colors.accentYellow
                            : DesignTokens.Colors.textPrimary,
                        lineWidth: DesignTokens.BottomDock.shutterRingLineWidth
                    )
                    .frame(
                        width: DesignTokens.BottomDock.shutterOuterDiameter,
                        height: DesignTokens.BottomDock.shutterOuterDiameter
                    )

                if state.countdownRemaining > 0 {
                    Circle()
                        .fill(DesignTokens.Colors.accentYellow)
                        .frame(
                            width: DesignTokens.BottomDock.shutterInnerPhotoDiameter,
                            height: DesignTokens.BottomDock.shutterInnerPhotoDiameter
                        )
                    Text("\(state.countdownRemaining)")
                        .font(DesignTokens.Typography.miSans(size: 26, weight: .bold, monospacedDigits: true))
                        .foregroundColor(DesignTokens.Colors.canvasBlack)
                } else if state.mode.isVideoMode {
                    RoundedRectangle(
                        cornerRadius: state.isRecording
                            ? DesignTokens.BottomDock.shutterStopCornerRadius
                            : DesignTokens.BottomDock.shutterInnerVideoDiameter * 0.5,
                        style: .continuous
                    )
                    .fill(DesignTokens.Colors.recordRed)
                    .frame(
                        width: state.isRecording
                            ? DesignTokens.BottomDock.shutterStopSquareSize
                            : DesignTokens.BottomDock.shutterInnerVideoDiameter,
                        height: state.isRecording
                            ? DesignTokens.BottomDock.shutterStopSquareSize
                            : DesignTokens.BottomDock.shutterInnerVideoDiameter
                    )
                    .animation(DesignTokens.Motion.controlToggle, value: state.isRecording)
                } else {
                    Circle()
                        .fill(
                            state.mode == .night
                                ? DesignTokens.Colors.accentYellow
                                : DesignTokens.Colors.textPrimary
                        )
                        .frame(
                            width: DesignTokens.BottomDock.shutterInnerPhotoDiameter,
                            height: DesignTokens.BottomDock.shutterInnerPhotoDiameter
                        )
                        .scaleEffect(isPressed || state.isCapturing ? 0.88 : 1.0)
                        .animation(DesignTokens.Motion.shutterPress, value: isPressed || state.isCapturing)
                }
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isPressed { isPressed = true }
                }
                .onEnded { _ in
                    isPressed = false
                }
        )
        .accessibilityLabel(state.mode.isVideoMode ? (state.isRecording ? "Stop recording" : "Start recording") : "Take photo")
    }

    // MARK: - Left: 54pt Gallery Thumbnail or Recording Pause/Resume

    @ViewBuilder
    private var leftAccessory: some View {
        if state.isRecording {
            Button(action: { state.toggleRecordingPause() }) {
                ZStack {
                    Circle()
                        .fill(DesignTokens.Colors.operationFill12)
                        .frame(
                            width: DesignTokens.BottomDock.thumbnailDiameter,
                            height: DesignTokens.BottomDock.thumbnailDiameter
                        )
                    CamVectorIcon(
                        state.isRecordingPaused ? DesignTokens.Icons.recPlay : DesignTokens.Icons.recPause,
                        size: 22,
                        color: DesignTokens.Colors.textPrimary
                    )
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(state.isRecordingPaused ? "Resume recording" : "Pause recording")
        } else {
            Button(action: { state.showGallerySheet = true }) {
                ZStack {
                    Circle()
                        .fill(DesignTokens.Colors.operationFill12)
                        .frame(
                            width: DesignTokens.BottomDock.thumbnailDiameter,
                            height: DesignTokens.BottomDock.thumbnailDiameter
                        )

                    if let cg = state.latestCapture?.thumbnailImage {
                        Image(decorative: cg, scale: 1.0)
                            .resizable()
                            .scaledToFill()
                            .frame(
                                width: DesignTokens.BottomDock.thumbnailDiameter,
                                height: DesignTokens.BottomDock.thumbnailDiameter
                            )
                            .clipShape(Circle())
                    } else {
                        CamVectorIcon(
                            DesignTokens.Icons.gallery,
                            size: 24,
                            color: DesignTokens.Colors.modeInactiveText
                        )
                    }
                }
                .overlay(
                    Circle()
                        .stroke(DesignTokens.Colors.hairlineWhite20, lineWidth: 1.0)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open captured photos")
        }
    }

    // MARK: - Right: 54pt Flip Camera (`ic_vector_picker_cv.xml`) or Video Snapshot

    @ViewBuilder
    private var rightAccessory: some View {
        if state.isRecording {
            Button(action: { state.captureVideoSnapshot() }) {
                ZStack {
                    Circle()
                        .fill(DesignTokens.Colors.operationFill12)
                        .frame(
                            width: DesignTokens.BottomDock.flipButtonDiameter,
                            height: DesignTokens.BottomDock.flipButtonDiameter
                        )
                    Circle()
                        .fill(DesignTokens.Colors.textPrimary)
                        .frame(width: 20, height: 20)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Capture snapshot")
        } else {
            Button(action: { state.toggleCameraPosition() }) {
                ZStack {
                    Circle()
                        .fill(DesignTokens.Colors.operationFill12)
                        .frame(
                            width: DesignTokens.BottomDock.flipButtonDiameter,
                            height: DesignTokens.BottomDock.flipButtonDiameter
                        )
                    CamVectorIcon(
                        DesignTokens.Icons.flipCamera,
                        size: 32,
                        color: DesignTokens.Colors.textPrimary
                    )
                    .rotationEffect(.degrees(state.position == .front ? 180 : 0))
                    .animation(DesignTokens.Motion.controlToggle, value: state.position)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Switch camera")
        }
    }
}
