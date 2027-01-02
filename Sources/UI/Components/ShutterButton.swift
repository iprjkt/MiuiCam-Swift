import SwiftUI

/// HyperOS Camera v1.1.0 Shutter Row:
/// - Leading: Rounded-rect gallery thumbnail (`radius: 10`), fading smoothly in Video mode (or when a photo exists)
/// - Center: Concentric shutter with smooth `.easeInOut(duration: 0.25)` fill color morph (`#FFFFFF` <-> `#FF1E1E`)
/// - Trailing: `#1A1A1A` circle flip camera button (`cam_flip`)
public struct ShutterButton: View {
    @ObservedObject var state: CameraState
    @State private var isPressed: Bool = false

    public init(state: CameraState) {
        self.state = state
    }

    private var innerShutterColor: Color {
        if state.countdownRemaining > 0 {
            return DesignTokens.Colors.accentActive
        }
        return state.mode.isVideoMode
            ? DesignTokens.Colors.recordRed
            : DesignTokens.Colors.textPrimary
    }

    private var innerShutterSize: CGFloat {
        if state.mode.isVideoMode && state.isRecording {
            return DesignTokens.BottomDock.shutterStopSquareSize
        }
        return DesignTokens.BottomDock.shutterInnerPhotoDiameter
    }

    private var innerShutterRadius: CGFloat {
        if state.mode.isVideoMode && state.isRecording {
            return DesignTokens.BottomDock.shutterStopCornerRadius
        }
        return DesignTokens.BottomDock.shutterInnerPhotoDiameter * 0.5
    }

    private var showGalleryThumbnail: Bool {
        if state.latestCapture != nil { return true }
        return state.mode.isVideoMode && !state.isSwitchingMode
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

    // MARK: - Center Concentric Shutter with Smooth Color Morph

    private var shutterCore: some View {
        Button(action: { state.handleShutterPressed() }) {
            ZStack {
                Circle()
                    .stroke(
                        DesignTokens.Colors.textPrimary,
                        lineWidth: DesignTokens.BottomDock.shutterRingLineWidth
                    )
                    .frame(
                        width: DesignTokens.BottomDock.shutterOuterDiameter,
                        height: DesignTokens.BottomDock.shutterOuterDiameter
                    )

                // Single inner shape so fill color smoothly interpolates White <-> Red (soft pink midpoint!)
                RoundedRectangle(cornerRadius: innerShutterRadius, style: .continuous)
                    .fill(innerShutterColor)
                    .frame(width: innerShutterSize, height: innerShutterSize)
                    .scaleEffect((isPressed || state.isCapturing) && !state.isRecording ? 0.88 : 1.0)
                    .animation(DesignTokens.Motion.shutterColorMorph, value: state.mode.isVideoMode)
                    .animation(DesignTokens.Motion.controlToggle, value: state.isRecording)
                    .animation(DesignTokens.Motion.shutterPress, value: isPressed || state.isCapturing)

                if state.countdownRemaining > 0 {
                    Text("\(state.countdownRemaining)")
                        .font(DesignTokens.Typography.miSans(size: 26, weight: .bold, monospacedDigits: true))
                        .foregroundColor(DesignTokens.Colors.canvasBlack)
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

    // MARK: - Leading: Rounded-Rect Gallery Thumbnail (`radius: 10`) or Recording Pause

    @ViewBuilder
    private var leftAccessory: some View {
        if state.isRecording {
            Button(action: { state.toggleRecordingPause() }) {
                ZStack {
                    Circle()
                        .fill(DesignTokens.Colors.surfaceCircleBtn)
                        .frame(
                            width: DesignTokens.BottomDock.flipButtonDiameter,
                            height: DesignTokens.BottomDock.flipButtonDiameter
                        )
                    CamVectorIcon(
                        state.isRecordingPaused ? DesignTokens.Icons.recPlay : DesignTokens.Icons.recPause,
                        size: 20,
                        color: DesignTokens.Colors.textPrimary
                    )
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(state.isRecordingPaused ? "Resume recording" : "Pause recording")
        } else {
            ZStack {
                if showGalleryThumbnail {
                    Button(action: { state.showGallerySheet = true }) {
                        ZStack {
                            RoundedRectangle(cornerRadius: DesignTokens.Radius.thumbnail, style: .continuous)
                                .fill(DesignTokens.Colors.surfaceCircleBtn)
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
                                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.thumbnail, style: .continuous))
                            } else {
                                CamVectorIcon(
                                    DesignTokens.Icons.gallery,
                                    size: 22,
                                    color: DesignTokens.Colors.textSecondary
                                )
                            }
                        }
                        .overlay(
                            RoundedRectangle(cornerRadius: DesignTokens.Radius.thumbnail, style: .continuous)
                                .stroke(DesignTokens.Colors.hairlineWhite20, lineWidth: 0.75)
                        )
                    }
                    .buttonStyle(.plain)
                    .transition(.opacity)
                    .accessibilityLabel("Open captured photos")
                }
            }
            .animation(DesignTokens.Motion.blurReveal, value: showGalleryThumbnail)
        }
    }

    // MARK: - Trailing: Circle Flip Camera Button (`#1A1A1A`) or Video Snapshot

    @ViewBuilder
    private var rightAccessory: some View {
        if state.isRecording {
            Button(action: { state.captureVideoSnapshot() }) {
                ZStack {
                    Circle()
                        .fill(DesignTokens.Colors.surfaceCircleBtn)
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
                        .fill(
                            state.usesTranslucentBottomChrome
                                ? DesignTokens.Colors.surfaceFloating
                                : DesignTokens.Colors.surfaceCircleBtn
                        )
                        .frame(
                            width: DesignTokens.BottomDock.flipButtonDiameter,
                            height: DesignTokens.BottomDock.flipButtonDiameter
                        )
                    CamVectorIcon(
                        DesignTokens.Icons.flipCamera,
                        size: DesignTokens.BottomDock.flipGlyphSize,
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
