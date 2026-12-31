import SwiftUI

/// Root camera view adhering strictly to HyperOS 2 / MIUIX (`DesignTokens` + MiSans + 35 extracted APK vectors):
/// - Zero SF Symbols across all primary & secondary controls
/// - Top Bar (`48pt`) + `TopMenuSheet` (`36pt` bottom squircle overlay)
/// - Edge-to-edge viewfinder with tap-to-focus (`68pt` reticle + `cam_focus_sun`), pinch zoom,
///   horizontal mode swipe, centered `ZoomSelector`, and bottom-right floating `cam_macro` + `cam_filter` pills
/// - Pure-black AMOLED bottom dock with optional frameless `ProControlsBar`, `ModeCarousel` (plus More Modes
///   squircle sheet), and exact-proportion `ShutterButton` dock above the home indicator safe area.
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
            DesignTokens.Colors.canvasBlack.ignoresSafeArea()

            VStack(spacing: 0) {
                TopControlBar(state: state)
                    .zIndex(30)

                ZStack(alignment: .top) {
                    viewfinderRegion
                        .zIndex(1)

                    if state.isTopDrawerExpanded {
                        DesignTokens.Colors.modalScrim
                            .contentShape(Rectangle())
                            .onTapGesture {
                                withAnimation(DesignTokens.Motion.sheetExit) {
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
                DesignTokens.Colors.canvasBlack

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
                            .font(DesignTokens.Typography.miSans(size: 12.5, weight: .semibold))
                            .foregroundColor(DesignTokens.Colors.accentYellow)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(DesignTokens.Colors.capsuleTipBackground))
                            .transition(.opacity)
                    }

                    Spacer()

                    // Bottom viewfinder bar: centered ZoomSelector + bottom-right floating Macro & Filter pills
                    ZStack(alignment: .bottom) {
                        if !state.activeZoomPresets.isEmpty && state.mode != .panorama && state.mode != .ultraHD {
                            ZoomSelector(state: state)
                        }

                        if !state.isRecording {
                            HStack {
                                if state.capabilities.supportsMacroLens && state.position == .rear {
                                    floatingCornerPill(
                                        icon: DesignTokens.Icons.macro,
                                        active: state.lens == .macro,
                                        accessibilityLabel: "Toggle Macro Lens"
                                    ) {
                                        state.toggleMacroLens()
                                    }
                                }

                                Spacer()

                                floatingCornerPill(
                                    icon: DesignTokens.Icons.filter,
                                    active: false,
                                    accessibilityLabel: "Filters"
                                ) {
                                    state.showTransientBanner("Filters: Original")
                                }
                            }
                            .padding(.horizontal, DesignTokens.TopBar.horizontalPadding)
                            .frame(height: DesignTokens.ZoomPill.pillHeight)
                        }
                    }
                    .padding(.bottom, 12)
                }
                .padding(.top, 10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func floatingCornerPill(
        icon: String,
        active: Bool,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(DesignTokens.Colors.zoomCapsuleBackground)
                    .overlay(
                        Circle()
                            .stroke(
                                active ? DesignTokens.Colors.accentYellow : DesignTokens.Colors.operationFill12,
                                lineWidth: 0.75
                            )
                    )
                    .frame(
                        width: DesignTokens.ZoomPill.sideActionDiameter,
                        height: DesignTokens.ZoomPill.sideActionDiameter
                    )
                CamVectorIcon(
                    icon,
                    size: 24,
                    color: active ? DesignTokens.Colors.accentYellow : DesignTokens.Colors.textPrimary
                )
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }

    private var bottomDock: some View {
        VStack(spacing: 4) {
            if state.mode.supportsProControls {
                ProControlsBar(state: state)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            ModeCarousel(state: state) {
                withAnimation(DesignTokens.Motion.sheetEnter) {
                    showMoreModesPanel = true
                }
            }

            ShutterButton(state: state)
        }
        .padding(.top, 2)
        .padding(.bottom, DesignTokens.BottomDock.bottomSafeMargin)
        .background(DesignTokens.Colors.canvasBlack)
    }

    // MARK: - More Modes Overlay (`layout/f8e.xml` `more_mode_panel`)

    private var moreModesOverlay: some View {
        ZStack(alignment: .bottom) {
            DesignTokens.Colors.modalScrim
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(DesignTokens.Motion.sheetExit) {
                        showMoreModesPanel = false
                    }
                }

            VStack(spacing: 16) {
                Capsule()
                    .fill(DesignTokens.Colors.handleWhite30)
                    .frame(
                        width: DesignTokens.ModeBar.dragBarWidth,
                        height: DesignTokens.ModeBar.dragBarHeight
                    )
                    .padding(.top, 12)

                Text("Camera Modes")
                    .font(DesignTokens.Typography.miSans(size: 14, weight: .semibold))
                    .foregroundColor(DesignTokens.Colors.textPrimary)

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
                            withAnimation(DesignTokens.Motion.sheetExit) {
                                showMoreModesPanel = false
                            }
                        }) {
                            VStack(spacing: 8) {
                                ZStack {
                                    RoundedRectangle(
                                        cornerRadius: DesignTokens.ModeBar.moreModesTileRadius,
                                        style: .continuous
                                    )
                                    .fill(
                                        selected
                                            ? DesignTokens.Colors.accentYellow.opacity(0.20)
                                            : DesignTokens.Colors.operationFill12
                                    )
                                    .frame(width: 56, height: 56)

                                    CamVectorIcon(
                                        item.iconAssetName,
                                        size: 28,
                                        color: selected
                                            ? DesignTokens.Colors.accentYellow
                                            : DesignTokens.Colors.textPrimary
                                    )
                                }
                                Text(item.rawValue)
                                    .font(DesignTokens.Typography.miSans(size: 11.5, weight: selected ? .semibold : .medium))
                                    .foregroundColor(
                                        selected
                                            ? DesignTokens.Colors.accentYellow
                                            : DesignTokens.Colors.modeInactiveText
                                    )
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, DesignTokens.ModeBar.moreModesGridPadding)
                .padding(.bottom, 28)
            }
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .fill(DesignTokens.Colors.topMenuSheetSurface)
            )
            .padding(.horizontal, 6)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    // MARK: - Overlays

    private var recordingTimerPill: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(state.isRecordingPaused ? DesignTokens.Colors.accentAmber : DesignTokens.Colors.recordRed)
                .frame(width: 8, height: 8)
            Text(state.formattedRecordingTime)
                .font(DesignTokens.Typography.timerBadge)
                .foregroundColor(DesignTokens.Colors.textPrimary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Capsule().fill(DesignTokens.Colors.capsuleTipBackground))
    }

    private var panoramaGuideOverlay: some View {
        VStack {
            Spacer()
            ZStack {
                Rectangle()
                    .fill(DesignTokens.Colors.capsuleTipBackground)
                    .frame(height: 54)
                Rectangle()
                    .fill(DesignTokens.Colors.accentYellow.opacity(0.85))
                    .frame(height: 1.5)
                CamVectorIcon(
                    DesignTokens.Icons.panoArrow,
                    size: 22,
                    color: DesignTokens.Colors.accentYellow
                )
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
                    withAnimation(DesignTokens.Motion.sheetEnter) {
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
                .stroke(DesignTokens.Colors.accentYellow, lineWidth: 1.5)
                .frame(
                    width: DesignTokens.FocusReticle.reticleDiameter,
                    height: DesignTokens.FocusReticle.reticleDiameter
                )
                .overlay(
                    Circle()
                        .fill(DesignTokens.Colors.accentYellow.opacity(0.85))
                        .frame(width: 3.5, height: 3.5)
                )

            VStack(spacing: 2) {
                CamVectorIcon(
                    DesignTokens.Icons.focusSun,
                    size: DesignTokens.FocusReticle.sunIconSize,
                    color: DesignTokens.Colors.accentAmber
                )
                if abs(exposureBiasEV) >= 0.05 {
                    Text(String(format: "%+.1f", exposureBiasEV))
                        .font(DesignTokens.Typography.miSans(size: 10, weight: .semibold, monospacedDigits: true))
                        .foregroundColor(DesignTokens.Colors.accentYellow)
                }
            }
        }
        .position(x: min(max(px, 48), containerSize.width - 48),
                  y: min(max(py, 48), containerSize.height - 48))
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
                DesignTokens.Colors.canvasBlack.ignoresSafeArea()
                if state.capturedItems.isEmpty {
                    VStack(spacing: 12) {
                        CamVectorIcon(
                            DesignTokens.Icons.gallery,
                            size: 40,
                            color: DesignTokens.Colors.textMuted48
                        )
                        Text("No Captures Yet")
                            .font(DesignTokens.Typography.miSans(size: 16, weight: .semibold))
                            .foregroundColor(DesignTokens.Colors.textPrimary)
                        Text("Captured photos appear here and are written to DCIM when writable.")
                            .font(DesignTokens.Typography.miSans(size: 13, weight: .regular))
                            .foregroundColor(DesignTokens.Colors.modeInactiveText)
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
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.summary)
                                    .font(DesignTokens.Typography.miSans(size: 13.5, weight: .semibold))
                                    .foregroundColor(DesignTokens.Colors.textPrimary)
                                if let path = item.fileURL?.path {
                                    Text(path)
                                        .font(DesignTokens.Typography.miSans(size: 11, weight: .regular, monospacedDigits: true))
                                        .foregroundColor(DesignTokens.Colors.textMuted48)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .listRowBackground(DesignTokens.Colors.miuixSurfaceContainer)
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Captures")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(DesignTokens.Typography.miSans(size: 15, weight: .semibold))
                        .foregroundColor(DesignTokens.Colors.accentYellow)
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
                Section(header: Text("Backend & Hardware").font(DesignTokens.Typography.miSans(size: 12, weight: .medium))) {
                    row("Active Backend", state.capabilities.kind.rawValue)
                    row("Sensor Pipeline", state.capabilities.sensorDescription)
                    row("Endpoint", state.capabilities.diagnosticsEndpoint)
                }

                Section(header: Text("Viewfinder").font(DesignTokens.Typography.miSans(size: 12, weight: .medium))) {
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
                        .font(DesignTokens.Typography.miSans(size: 15, weight: .semibold))
                        .foregroundColor(DesignTokens.Colors.accentYellow)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func row(_ key: String, _ value: String) -> some View {
        HStack {
            Text(key)
                .font(DesignTokens.Typography.miSans(size: 14, weight: .regular))
            Spacer()
            Text(value)
                .font(DesignTokens.Typography.miSans(size: 12, weight: .medium, monospacedDigits: true))
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
    }
}
