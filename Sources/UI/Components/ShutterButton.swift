import SwiftUI

/// HyperOS Camera v1.1.0 Shutter Row (`code.json` bottomControls.sections.shutterRow):
/// - Leading: `galleryThumbnail` rounded rectangle (`cornerRadius: 10`), shown in Video mode or when a capture exists
/// - Center: `shutterButton` — `#FFFFFF` outer ring + thin black gap + `#FFFFFF` photo fill / `#FF1E1E` video fill
/// - Trailing: `switchCameraButton` — circle `#1A1A1A` (`surfaceCircleBtn`) + `cam_flip` (`#FFFFFF`)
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

    // MARK: - Center Concentric Shutter

    private var shutterCore: some View {
        Button(action: { state.handleShutterPressed() }) {
            ZStack {
                // Outer white ring (`shutterRing`)
                Circle()
                    .stroke(
                        DesignTokens.Colors.textPrimary,
                        lineWidth: DesignTokens.BottomDock.shutterRingLineWidth
                    )
                    .frame(
                        width: DesignTokens.BottomDock.shutterOuterDiameter,
                        height: DesignTokens.BottomDock.shutterOuterDiameter
                    )

                if state.countdownRemaining > 0 {
                    Circle()
                        .fill(DesignTokens.Colors.accentActive)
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
                        .fill(DesignTokens.Colors.textPrimary)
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
        } else if state.latestCapture != nil || state.mode.isVideoMode {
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
            .accessibilityLabel("Open captured photos")
        } else {
            // `code.json`: photo mode hides empty gallery slot with black chrome fallback
            Color.clear
                .frame(
                    width: DesignTokens.BottomDock.thumbnailDiameter,
                    height: DesignTokens.BottomDock.thumbnailDiameter
                )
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
                        .fill(DesignTokens.Colors.surfaceCircleBtn)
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
