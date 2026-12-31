import SwiftUI

/// Bottom capture dock: Gallery thumbnail (left), MIUI concentric ShutterButton (center), Flip / Snapshot (right).
public struct ShutterButton: View {
    @ObservedObject var state: CameraState
    @State private var isPressed: Bool = false

    public init(state: CameraState) {
        self.state = state
    }

    public var body: some View {
        HStack {
            leftAccessory
                .frame(width: 64, height: 64)

            Spacer()

            shutterCore

            Spacer()

            rightAccessory
                .frame(width: 64, height: 64)
        }
        .padding(.horizontal, 28)
        .frame(height: 92)
    }

    // MARK: - Center Concentric Shutter

    private var shutterCore: some View {
        Button(action: { state.handleShutterPressed() }) {
            ZStack {
                Circle()
                    .stroke(CamTheme.textPrimary, lineWidth: 3.5)
                    .frame(width: 74, height: 74)

                if state.countdownRemaining > 0 {
                    Circle()
                        .fill(CamTheme.accentYellow)
                        .frame(width: 60, height: 60)
                    Text("\(state.countdownRemaining)")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(CamTheme.canvasBlack)
                } else if state.mode.isVideoMode {
                    RoundedRectangle(
                        cornerRadius: state.isRecording ? 7 : 30,
                        style: .continuous
                    )
                    .fill(CamTheme.recordRed)
                    .frame(
                        width: state.isRecording ? 28 : 60,
                        height: state.isRecording ? 28 : 60
                    )
                    .animation(CamTheme.quickAnimation, value: state.isRecording)
                } else {
                    Circle()
                        .fill(state.mode == .night ? CamTheme.accentYellow : CamTheme.textPrimary)
                        .frame(width: 60, height: 60)
                        .scaleEffect(isPressed || state.isCapturing ? 0.86 : 1.0)
                        .animation(.easeOut(duration: 0.12), value: isPressed || state.isCapturing)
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

    // MARK: - Left: Gallery Thumbnail or Recording Pause

    @ViewBuilder
    private var leftAccessory: some View {
        if state.isRecording {
            Button(action: { state.toggleRecordingPause() }) {
                ZStack {
                    Circle()
                        .fill(CamTheme.capsuleDark)
                        .frame(width: 46, height: 46)
                        .overlay(Circle().stroke(CamTheme.hairline, lineWidth: 1))
                    Image(systemName: state.isRecordingPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(CamTheme.textPrimary)
                }
            }
            .buttonStyle(.plain)
        } else {
            Button(action: { state.showGallerySheet = true }) {
                ZStack {
                    Circle()
                        .fill(CamTheme.capsuleDark)
                        .frame(width: 48, height: 48)
                    if let cg = state.latestCapture?.thumbnailImage {
                        Image(decorative: cg, scale: 1.0)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 48, height: 48)
                            .clipShape(Circle())
                    } else {
                        Image(systemName: "photo.on.rectangle")
                            .font(.system(size: 18, weight: .regular))
                            .foregroundColor(CamTheme.textSecondary)
                    }
                }
                .overlay(Circle().stroke(CamTheme.hairline, lineWidth: 1.2))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open captured photos")
        }
    }

    // MARK: - Right: Camera Flip or Still Snapshot During Video

    @ViewBuilder
    private var rightAccessory: some View {
        if state.isRecording {
            Button(action: { state.captureVideoSnapshot() }) {
                ZStack {
                    Circle()
                        .fill(CamTheme.capsuleDark)
                        .frame(width: 46, height: 46)
                        .overlay(Circle().stroke(CamTheme.hairline, lineWidth: 1))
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
                        .fill(CamTheme.capsuleDark)
                        .frame(width: 46, height: 46)
                        .overlay(Circle().stroke(CamTheme.hairline, lineWidth: 1))
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 18, weight: .medium))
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
