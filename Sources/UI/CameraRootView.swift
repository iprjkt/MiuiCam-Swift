import SwiftUI

/// Root camera view assembling TopControlBar, framed Viewfinder + gestures, ZoomSelector,
/// ProControlsBar, ModeCarousel, and bottom ShutterButton dock.
public struct CameraRootView: View {
    @ObservedObject var state: CameraState
    @State private var pinchBaseZoom: CGFloat = 1.0
    @State private var isPinching: Bool = false

    public init(state: CameraState) {
        self.state = state
    }

    public var body: some View {
        ZStack {
            CamTheme.canvasBlack.ignoresSafeArea()

            VStack(spacing: 0) {
                TopControlBar(state: state)
                    .zIndex(20)

                viewfinderRegion
                    .zIndex(1)

                bottomDock
                    .zIndex(10)
            }
        }
        .preferredColorScheme(.dark)
        .statusBar(hidden: true)
        .onAppear { state.onAppear() }
        .onDisappear { state.onDisappear() }
        .sheet(isPresented: $state.showGallerySheet) {
            GalleryReviewSheet(state: state)
        }
        .sheet(isPresented: $state.showSettingsSheet) {
            CameraSettingsSheet(state: state)
        }
    }

    // MARK: - Viewfinder Region

    private var viewfinderRegion: some View {
        GeometryReader { geo in
            let frameSize = fittedViewfinderSize(in: geo.size)

            ZStack {
                CamTheme.canvasBlack

                ZStack {
                    state.backend.previewView

                    if state.gridEnabled {
                        RuleOfThirdsGrid()
                    }

                    if state.mode == .panorama {
                        panoramaGuideOverlay
                    }

                    if let pt = state.focusPoint {
                        FocusReticleView(
                            normalizedPoint: pt,
                            containerSize: frameSize,
                            exposureBiasEV: state.focusExposureOffset
                        )
                    }

                    if state.showShutterFlash {
                        Color.black.opacity(0.75)
                    }
                }
                .frame(width: frameSize.width, height: frameSize.height)
                .clipped()
                .contentShape(Rectangle())
                .gesture(viewfinderTapGesture(in: frameSize))
                .simultaneousGesture(viewfinderPinchGesture)
                .simultaneousGesture(viewfinderModeSwipeGesture)

                // Top-center live video recording timer or transient status pill
                VStack(spacing: 8) {
                    if state.isRecording {
                        recordingTimerPill
                    } else if let banner = state.statusBanner {
                        Text(banner)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(CamTheme.accentYellow)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(CamTheme.capsuleDark)
                            .clipShape(Capsule())
                            .transition(.opacity)
                    }

                    Spacer()

                    if !state.activeZoomPresets.isEmpty && state.mode != .panorama && state.mode != .ultraHD {
                        ZoomSelector(state: state)
                            .padding(.bottom, 12)
                    }
                }
                .padding(.top, 10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var bottomDock: some View {
        VStack(spacing: 6) {
            if state.mode.supportsProControls {
                ProControlsBar(state: state)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            ModeCarousel(state: state)

            ShutterButton(state: state)
        }
        .padding(.top, 6)
        .padding(.bottom, 4)
        .background(CamTheme.canvasBlack)
    }

    // MARK: - Overlays

    private var recordingTimerPill: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(state.isRecordingPaused ? CamTheme.accentAmber : CamTheme.recordRed)
                .frame(width: 8, height: 8)
            Text(state.formattedRecordingTime)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundColor(CamTheme.textPrimary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(CamTheme.capsuleDark)
        .clipShape(Capsule())
    }

    private var panoramaGuideOverlay: some View {
        VStack {
            Spacer()
            ZStack {
                Rectangle()
                    .fill(CamTheme.capsuleDark)
                    .frame(height: 54)
                Rectangle()
                    .fill(CamTheme.accentYellow.opacity(0.85))
                    .frame(height: 1.5)
                Image(systemName: "arrow.right")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(CamTheme.accentYellow)
            }
            .padding(.horizontal, 24)
            Spacer()
        }
    }

    // MARK: - Gestures

    private func viewfinderTapGesture(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onEnded { value in
                let dx = abs(value.translation.width)
                let dy = abs(value.translation.height)
                guard dx < 8, dy < 8, size.width > 0, size.height > 0 else { return }
                let norm = CGPoint(
                    x: min(max(value.location.x / size.width, 0.0), 1.0),
                    y: min(max(value.location.y / size.height, 0.0), 1.0)
                )
                state.handleTapToFocus(normalizedPoint: norm)
            }
    }

    private var viewfinderPinchGesture: some Gesture {
        MagnificationGesture()
            .onChanged { scale in
                if !isPinching {
                    isPinching = true
                    pinchBaseZoom = state.zoomFactor
                }
                state.setZoom(pinchBaseZoom * scale)
            }
            .onEnded { _ in
                isPinching = false
            }
    }

    private var viewfinderModeSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 44)
            .onEnded { value in
                guard !state.isRecording else { return }
                let dx = value.translation.width
                let dy = value.translation.height
                guard abs(dx) > abs(dy) * 1.4, abs(dx) > 52 else { return }
                state.stepMode(delta: dx < 0 ? 1 : -1)
            }
    }

    private func fittedViewfinderSize(in available: CGSize) -> CGSize {
        guard let ratio = state.aspectRatio.portraitHeightToWidth else {
            return available
        }
        let targetH = available.width * ratio
        if targetH <= available.height {
            return CGSize(width: available.width, height: targetH)
        }
        let targetW = available.height / ratio
        return CGSize(width: targetW, height: available.height)
    }
}

// MARK: - Viewfinder Helpers

private struct RuleOfThirdsGrid: View {
    var body: some View {
        GeometryReader { geo in
            Path { path in
                let w = geo.size.width
                let h = geo.size.height
                for i in 1...2 {
                    let x = w * CGFloat(i) / 3.0
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: h))
                    let y = h * CGFloat(i) / 3.0
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: w, y: y))
                }
            }
            .stroke(Color.white.opacity(0.28), lineWidth: 0.75)
        }
        .allowsHitTesting(false)
    }
}

private struct FocusReticleView: View {
    let normalizedPoint: CGPoint
    let containerSize: CGSize
    let exposureBiasEV: Double

    var body: some View {
        let px = normalizedPoint.x * containerSize.width
        let py = normalizedPoint.y * containerSize.height

        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(CamTheme.accentYellow, lineWidth: 1.5)
                .frame(width: 68, height: 68)
                .overlay(
                    Circle()
                        .fill(CamTheme.accentYellow.opacity(0.85))
                        .frame(width: 4, height: 4)
                )

            VStack(spacing: 2) {
                Image(systemName: "sun.max.fill")
                    .font(.system(size: 13))
                    .foregroundColor(CamTheme.accentAmber)
                if abs(exposureBiasEV) >= 0.05 {
                    Text(String(format: "%+.1f", exposureBiasEV))
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundColor(CamTheme.accentYellow)
                }
            }
        }
        .position(x: min(max(px, 46), containerSize.width - 46),
                  y: min(max(py, 46), containerSize.height - 46))
        .allowsHitTesting(false)
    }
}

// MARK: - Lightweight Gallery & Settings Sheets

private struct GalleryReviewSheet: View {
    @ObservedObject var state: CameraState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            ZStack {
                CamTheme.canvasBlack.ignoresSafeArea()
                if state.capturedItems.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 36, weight: .light))
                            .foregroundColor(CamTheme.textMuted)
                        Text("No Captures Yet")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(CamTheme.textPrimary)
                        Text("Captured photos appear here and are written to DCIM when writable.")
                            .font(.system(size: 13))
                            .foregroundColor(CamTheme.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                } else {
                    List(state.capturedItems) { item in
                        HStack(spacing: 12) {
                            if let cg = item.thumbnailImage {
                                Image(decorative: cg, scale: 1.0)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 56, height: 56)
                                    .cornerRadius(8)
                                    .clipped()
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.summary)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundColor(CamTheme.textPrimary)
                                if let path = item.fileURL?.path {
                                    Text(path)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(CamTheme.textMuted)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .listRowBackground(Color(white: 0.08))
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Captures")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundColor(CamTheme.accentYellow)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct CameraSettingsSheet: View {
    @ObservedObject var state: CameraState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Backend & Hardware")) {
                    row("Active Backend", state.capabilities.kind.rawValue)
                    row("Sensor Pipeline", state.capabilities.sensorDescription)
                    row("Endpoint", state.capabilities.diagnosticsEndpoint)
                }

                Section(header: Text("Viewfinder")) {
                    Toggle("Rule-of-Thirds Grid", isOn: $state.gridEnabled)
                    Toggle("AI Scene Detection", isOn: $state.aiEnabled)
                    Toggle("Pro RAW10 Capture", isOn: Binding(
                        get: { state.proParams.rawCaptureEnabled },
                        set: { enabled in state.updateProParameters { $0.rawCaptureEnabled = enabled } }
                    ))
                }
            }
            .navigationTitle("Camera Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundColor(CamTheme.accentYellow)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func row(_ key: String, _ value: String) -> some View {
        HStack {
            Text(key)
            Spacer()
            Text(value)
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
    }
}
