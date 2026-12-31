import SwiftUI

/// Root camera view modeled after HyperOS 2 Camera (`MiuiCamera`):
/// - Minimal Top Bar with centered chevron opening `TopMenuSheet` overlay (no layout jump)
/// - Edge-to-edge framed viewfinder with tap-to-focus, pinch zoom, horizontal mode swipe,
///   bottom-centered `ZoomSelector`, and optional floating macro badge
/// - Bottom pure-black AMOLED dock with optional frameless `ProControlsBar`, side-fading
///   `ModeCarousel` (plus More Modes sheet), and concentric `ShutterButton` dock.
public struct CameraRootView: View {
    @ObservedObject var state: CameraState
    @State private var pinchBaseZoom: CGFloat = 1.0
    @State private var isPinching: Bool = false
    @State private var showMoreModesPanel: Bool = false

    public init(state: CameraState) {
        self.state = state
    }

    public var body: some View {
        ZStack {
            CamTheme.canvasBlack.ignoresSafeArea()

            VStack(spacing: 0) {
                TopControlBar(state: state)
                    .zIndex(30)

                ZStack(alignment: .top) {
                    viewfinderRegion
                        .zIndex(1)

                    // Top Menu Sheet overlays viewfinder top without shifting layout (like HyperOS 2)
                    if state.isTopDrawerExpanded {
                        Color.black.opacity(0.35)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                withAnimation(CamTheme.quickAnimation) {
                                    state.isTopDrawerExpanded = false
                                }
                            }
                            .zIndex(20)

                        TopMenuSheet(state: state)
                            .transition(.move(edge: .top).combined(with: .opacity))
                            .zIndex(25)
                    }
                }
                .clipped()

                bottomDock
                    .zIndex(10)
            }

            // More Modes bottom overlay panel (f8e.xml more_mode_panel)
            if showMoreModesPanel {
                moreModesOverlay
                    .zIndex(40)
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

                // Top-center recording timer or transient status pill + bottom zoom row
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

                    // Bottom viewfinder overlay row: centered ZoomSelector + subtle right Macro pill
                    ZStack {
                        if !state.activeZoomPresets.isEmpty && state.mode != .panorama && state.mode != .ultraHD {
                            ZoomSelector(state: state)
                        }

                        if state.capabilities.supportsMacroLens && state.position == .rear && !state.isRecording {
                            HStack {
                                Spacer()
                                Button(action: { state.toggleMacroLens() }) {
                                    Image(systemName: "camera.macro")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(state.lens == .macro ? CamTheme.accentYellow : CamTheme.textPrimary)
                                        .frame(width: 34, height: 34)
                                        .background(CamTheme.zoomCapsuleBg)
                                        .clipShape(Circle())
                                        .overlay(
                                            Circle()
                                                .stroke(
                                                    state.lens == .macro ? CamTheme.accentYellow : CamTheme.zoomCapsuleStroke,
                                                    lineWidth: 0.75
                                                )
                                        )
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Toggle Macro Lens")
                            }
                            .padding(.horizontal, 16)
                        }
                    }
                    .padding(.bottom, 12)
                }
                .padding(.top, 10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var bottomDock: some View {
        VStack(spacing: 2) {
            if state.mode.supportsProControls {
                ProControlsBar(state: state)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            ModeCarousel(state: state) {
                withAnimation(CamTheme.quickAnimation) {
                    showMoreModesPanel = true
                }
            }

            ShutterButton(state: state)
        }
        .padding(.top, 2)
        .padding(.bottom, 4)
        .background(CamTheme.canvasBlack)
    }

    // MARK: - More Modes Overlay (`more_mode_panel`)

    private var moreModesOverlay: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(CamTheme.quickAnimation) {
                        showMoreModesPanel = false
                    }
                }

            VStack(spacing: 16) {
                Capsule()
                    .fill(Color.white.opacity(0.30))
                    .frame(width: 32, height: 4)
                    .padding(.top, 10)

                Text("Camera Modes")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(CamTheme.textPrimary)

                let cols = [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ]
                LazyVGrid(columns: cols, spacing: 16) {
                    ForEach(CameraMode.allCases) { item in
                        let selected = (item == state.mode)
                        Button(action: {
                            state.selectMode(item)
                            withAnimation(CamTheme.quickAnimation) {
                                showMoreModesPanel = false
                            }
                        }) {
                            VStack(spacing: 8) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(selected ? CamTheme.accentYellow.opacity(0.20) : CamTheme.operationPillBg)
                                        .frame(width: 56, height: 56)
                                    Image(systemName: iconForMode(item))
                                        .font(.system(size: 20, weight: .medium))
                                        .foregroundColor(selected ? CamTheme.accentYellow : CamTheme.textPrimary)
                                }
                                Text(item.rawValue)
                                    .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                                    .foregroundColor(selected ? CamTheme.accentYellow : CamTheme.textSecondary)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(CamTheme.topMenuSurface)
            )
            .padding(.horizontal, 6)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func iconForMode(_ mode: CameraMode) -> String {
        switch mode {
        case .pro: return "slider.horizontal.3"
        case .video: return "video.fill"
        case .photo: return "camera.fill"
        case .portrait: return "person.crop.rectangle"
        case .night: return "moon.stars.fill"
        case .ultraHD: return "sparkles.rectangle.stack"
        case .panorama: return "pano.fill"
        case .documents: return "doc.text.viewfinder"
        }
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
                if dy > 56 && abs(dy) > abs(dx) * 1.4 {
                    withAnimation(CamTheme.quickAnimation) {
                        state.isTopDrawerExpanded = true
                    }
                    return
                }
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
            Circle()
                .stroke(CamTheme.accentYellow, lineWidth: 1.5)
                .frame(width: 64, height: 64)
                .overlay(
                    Circle()
                        .fill(CamTheme.accentYellow.opacity(0.85))
                        .frame(width: 3.5, height: 3.5)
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
