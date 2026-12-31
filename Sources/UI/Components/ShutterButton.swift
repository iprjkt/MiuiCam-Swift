import SwiftUI

/// Authentic HyperOS 2 bottom capture dock (`f4p.xml`):
/// - Left: `52x52pt` circular gallery thumbnail (`v9_thumbnail_layout`, `54dp` in APK)
/// - Center: `74x74pt` outer white ring + tight `62x62pt` inner shutter disc (`CameraSnapView`)
/// - Right: `50x50pt` `#1FFFFFFF` circular flip camera button (`v9_capture_picker_layout`, `54dp`)
public struct ShutterButton: View {
    @ObservedObject var state: CameraState
    @State private var isPressed: Bool = false

    public init(state: CameraState) {
        self.state = state
    }

    public var body: some View {
        HStack {
            leftAccessory
                .frame(width: 58, height: 58)

            Spacer()

            shutterCore

            Spacer()

            rightAccessory
                .frame(width: 58, height: 58)
        }
        .padding(.horizontal, 32)
        .frame(height: 94)
    }

    // MARK: - Center Concentric Shutter (tight HyperOS 2 ring/disc proportions)

    private var shutterCore: some View {
        Button(action: { state.handleShutterPressed() }) {
            ZStack {
                Circle()
                    .stroke(
                        state.mode == .pro ? CamTheme.accentYellow : CamTheme.textPrimary,
                        lineWidth: 3.5
                    )
                    .frame(width: 74, height: 74)

                if state.countdownRemaining > 0 {
                    Circle()
                        .fill(CamTheme.accentYellow)
                        .frame(width: 62, height: 62)
                    Text("\(state.countdownRemaining)")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(CamTheme.canvasBlack)
                } else if state.mode.isVideoMode {
                    RoundedRectangle(
                        cornerRadius: state.isRecording ? 6 : 29,
                        style: .continuous
                    )
                    .fill(CamTheme.recordRed)
                    .frame(
                        width: state.isRecording ? 26 : 58,
                        height: state.isRecording ? 26 : 58
                    )
                    .animation(CamTheme.quickAnimation, value: state.isRecording)
                } else {
                    Circle()
                        .fill(state.mode == .night ? CamTheme.accentYellow : CamTheme.textPrimary)
                        .frame(width: 62, height: 62)
                        .scaleEffect(isPressed || state.isCapturing ? 0.88 : 1.0)
                        .animation(.easeOut(duration: 0.11), value: isPressed || state.isCapturing)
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

    // MARK: - Left: 52pt Circular Gallery Thumbnail or Recording Pause

    @ViewBuilder
    private var leftAccessory: some View {
        if state.isRecording {
            Button(action: { state.toggleRecordingPause() }) {
                ZStack {
                    Circle()
                        .fill(CamTheme.operationPillBg)
                        .frame(width: 50, height: 50)
                    Image(systemName: state.isRecordingPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(CamTheme.textPrimary)
                }
            }
            .buttonStyle(.plain)
        } else {
            Button(action: { state.showGallerySheet = true }) {
                ZStack {
                    Circle()
                        .fill(Color(white: 0.12))
                        .frame(width: 52, height: 52)
                    if let cg = state.latestCapture?.thumbnailImage {
                        Image(decorative: cg, scale: 1.0)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 52, height: 52)
                            .clipShape(Circle())
                    } else {
                        Image(systemName: "photo")
                            .font(.system(size: 18, weight: .regular))
                            .foregroundColor(CamTheme.textMuted)
                    }
                }
                .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 1.0))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open captured photos")
        }
    }

    // MARK: - Right: 50pt Circular Flip Camera or Video Snapshot

    @ViewBuilder
    private var rightAccessory: some View {
        if state.isRecording {
            Button(action: { state.captureVideoSnapshot() }) {
                ZStack {
                    Circle()
                        .fill(CamTheme.operationPillBg)
                        .frame(width: 50, height: 50)
                    Circle()
                        .fill(CamTheme.textPrimary)
                        .frame(width: 20, height: 20)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Capture snapshot")
        } else {
            Button(action: { state.toggleCameraPosition() }) {
                ZStack {
                    Circle()
                        .fill(CamTheme.operationPillBg)
                        .frame(width: 50, height: 50)
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundColor(CamTheme.textPrimary)
                        .rotationEffect(.degrees(state.position == .front ? 180 : 0))
                        .animation(CamTheme.quickAnimation, value: state.position)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Switch camera")
        }
    }
}
