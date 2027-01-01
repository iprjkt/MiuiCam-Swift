import SwiftUI
import UIKit

/// Root HyperOS Camera v1.1.0 View (`code.json`):
/// - `statusBar` (`#000000` + trailing `#00E676` privacy dot)
/// - `topBar` (`flashToggle` leading, `quickSettingsToggle` center, `videoSpecBadge` trailing in video modes)
/// - `viewfinder` (3:4 default) with collapsed overlays (`exposureButton`, `zoomPresetPill`, `lensScanButton` +
///   `filterBeautyButton`) and expanded semi-circle `ZoomArcDial` (up to **20×** on S5KHM6 main camera!)
/// - `bottomControls` (generous spacing, optional `ProControlsBar`, `ModeCarousel` with top white bar,
///   `ShutterButton` with rounded-rect gallery & `#1A1A1A` flip circle)
/// - `QuickSettingsFloatingCard` (3×4 floating card) & `MoreModesBottomSheet` (3×3 gradient sheet)
public struct CameraRootView: View {
    @ObservedObject var state: CameraState
    @State private var pinchBaseZoom: CGFloat = 1.0
    @State private var isPinching: Bool = false

    public init(state: CameraState) {
        self.state = state
    }

    public var body: some View {
        GeometryReader { rootGeo in
            ZStack {
                DesignTokens.Colors.canvasBlack.ignoresSafeArea()

                VStack(spacing: 0) {
                    CameraStatusBar(state: state)
                        .zIndex(30)

                    TopControlBar(state: state)
                        .zIndex(30)

                    viewfinderRegion
                        .zIndex(1)

                    bottomControls
                        .zIndex(10)
                }

                // Floating Quick Settings Card (`code.json` overlays.quickSettings)
                if state.activeOverlay == .quickSettings {
                    ZStack(alignment: .top) {
                        DesignTokens.Colors.modalScrim
                            .ignoresSafeArea()
                            .onTapGesture { state.dismissOverlay() }

                        QuickSettingsFloatingCard(state: state)
                            .frame(height: min(rootGeo.size.height * 0.56, 460))
                            .padding(.top, DesignTokens.TopBar.statusStripHeight + DesignTokens.TopBar.height + 6)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    .zIndex(35)
                }

                // Full-width More Modes Bottom Sheet (`code.json` overlays.moreModes)
                if state.activeOverlay == .moreModes {
                    moreModesOverlay(totalHeight: rootGeo.size.height)
                        .zIndex(40)
                }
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

    // MARK: - Viewfinder Region (`code.json` regions.viewfinder)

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

                // Viewfinder overlays (top pills + bottom collapsed/expanded zoom controls)
                VStack(spacing: 8) {
                    if state.isRecording {
                        recordingTimerPill
                    } else if let banner = state.statusBanner {
                        Text(banner)
                            .font(DesignTokens.Typography.miSans(size: 12.5, weight: .semibold))
                            .foregroundColor(DesignTokens.Colors.accentActive)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(DesignTokens.Colors.capsuleTipBackground))
                            .transition(.opacity)
                    }

                    Spacer()

                    // Optional inline EV slider toggled by bottom-left `exposureButton`
                    if state.showExposureSlider && !state.zoomExpanded && state.activeOverlay == .none {
                        quickExposureTray
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }

                    // Collapsed & Expanded Zoom Controls kept mounted in one ZStack so
                    // long-press + drag never loses gesture tracking on expand
                    if !state.isRecording {
                        ZStack(alignment: .bottom) {
                            if state.activeOverlay == .none {
                                ZStack(alignment: .bottom) {
                                    // Bottom-center: Zoom Preset Pill
                                    if !state.activeZoomPresets.isEmpty && state.mode != .panorama && state.mode != .ultraHD {
                                        ZoomSelector(state: state)
                                    }

                                    HStack(alignment: .bottom) {
                                        // Bottom-left: Exposure (`±`) circle button
                                        Button(action: {
                                            state.hapticLight()
                                            withAnimation(DesignTokens.Motion.controlToggle) {
                                                state.showExposureSlider.toggle()
                                            }
                                        }) {
                                            ZStack {
                                                Circle()
                                                    .fill(DesignTokens.Colors.surfaceFloating)
                                                    .frame(
                                                        width: DesignTokens.ZoomPill.sideActionDiameter,
                                                        height: DesignTokens.ZoomPill.sideActionDiameter
                                                    )
                                                ExposurePlusMinusGlyph(
                                                    color: (state.showExposureSlider || abs(state.proParams.exposureBiasEV) >= 0.05)
                                                        ? DesignTokens.Colors.accentActive
                                                        : DesignTokens.Colors.textPrimary
                                                )
                                            }
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("Exposure compensation")

                                        Spacer()

                                        // Bottom-right vertical stack: `lensScanButton` + `filterBeautyButton`
                                        VStack(spacing: 12) {
                                            if state.capabilities.supportsMacroLens && state.position == .rear {
                                                Button(action: { state.toggleMacroLens() }) {
                                                    ZStack {
                                                        Circle()
                                                            .fill(DesignTokens.Colors.surfaceFloating)
                                                            .frame(
                                                                width: DesignTokens.ZoomPill.sideActionDiameter,
                                                                height: DesignTokens.ZoomPill.sideActionDiameter
                                                            )
                                                        LensDomeGlyph(
                                                            color: state.lens == .macro
                                                                ? DesignTokens.Colors.accentActive
                                                                : DesignTokens.Colors.textPrimary
                                                        )
                                                    }
                                                }
                                                .buttonStyle(.plain)
                                                .accessibilityLabel("Toggle Macro Lens")
                                            }

                                            Button(action: {
                                                state.hapticLight()
                                                state.showTransientBanner("Look: Natural")
                                            }) {
                                                ZStack {
                                                    Circle()
                                                        .fill(DesignTokens.Colors.surfaceFloating)
                                                        .frame(
                                                            width: DesignTokens.ZoomPill.sideActionDiameter,
                                                            height: DesignTokens.ZoomPill.sideActionDiameter
                                                        )
                                                    CamVectorIcon(
                                                        DesignTokens.Icons.filter,
                                                        size: 22,
                                                        color: DesignTokens.Colors.textPrimary
                                                    )
                                                }
                                            }
                                            .buttonStyle(.plain)
                                            .accessibilityLabel("Filters and beauty")
                                        }
                                    }
                                    .padding(.horizontal, DesignTokens.TopBar.horizontalPadding)
                                }
                                .padding(.bottom, 14)
                                .opacity(state.zoomExpanded ? 0.0 : 1.0)
                                .allowsHitTesting(!state.zoomExpanded)
                            }

                            if state.zoomExpanded {
                                ZoomArcDial(state: state)
                                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                                    .padding(.bottom, 4)
                            }
                        }
                    }
                }
                .padding(.top, 10)
                .frame(width: frameSize.width, height: frameSize.height)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var quickExposureTray: some View {
        HStack(spacing: 10) {
            Text(String(format: "EV %+.1f", state.proParams.exposureBiasEV))
                .font(DesignTokens.Typography.miSans(size: 12, weight: .semibold, monospacedDigits: true))
                .foregroundColor(DesignTokens.Colors.accentActive)
                .frame(width: 58, alignment: .leading)

            Slider(
                value: Binding(
                    get: { state.proParams.exposureBiasEV },
                    set: { newEV in
                        let q = (newEV * 2.0).rounded() / 2.0
                        state.updateProParameters { $0.exposureBiasEV = q }
                    }
                ),
                in: -2.0...2.0,
                step: 0.5
            )
            .tint(DesignTokens.Colors.accentActive)

            if abs(state.proParams.exposureBiasEV) >= 0.05 {
                Button("0") {
                    state.updateProParameters { $0.exposureBiasEV = 0.0 }
                }
                .font(DesignTokens.Typography.miSans(size: 12, weight: .bold))
                .foregroundColor(DesignTokens.Colors.textPrimary)
                .frame(width: 24, height: 24)
                .background(Circle().fill(DesignTokens.Colors.operationFill12))
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Capsule().fill(DesignTokens.Colors.surfaceSheet))
        .padding(.horizontal, 20)
    }

    // MARK: - Bottom Controls (`code.json` bottomControls with generous spacing)

    private var bottomControls: some View {
        VStack(spacing: 16) {
            if state.mode.supportsProControls {
                ProControlsBar(state: state)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            ModeCarousel(state: state) {
                state.openMoreModes()
            }

            ShutterButton(state: state)
        }
        .padding(.top, 14)
        .padding(.bottom, 10)
        .background(DesignTokens.Colors.canvasBlack)
    }

    // MARK: - More Modes Bottom Sheet (`code.json` overlays.moreModes)

    private func moreModesOverlay(totalHeight: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            DesignTokens.Colors.modalScrim
                .ignoresSafeArea()
                .onTapGesture { state.dismissOverlay() }

            VStack(spacing: 18) {
                // Top-center drag handle (`#B0B0B0` pill)
                Capsule()
                    .fill(DesignTokens.Colors.gestureIndicator)
                    .frame(
                        width: DesignTokens.ModeBar.dragBarWidth,
                        height: DesignTokens.ModeBar.dragBarHeight
                    )
                    .padding(.top, 12)

                let cols = [
                    GridItem(.flexible(), spacing: 14),
                    GridItem(.flexible(), spacing: 14),
                    GridItem(.flexible(), spacing: 14)
                ]

                LazyVGrid(columns: cols, spacing: 20) {
                    ForEach(CameraMode.moreSheetModes) { item in
                        let selected = (item == state.mode)
                        Button(action: { state.selectMode(item) }) {
                            VStack(spacing: 8) {
                                ZStack(alignment: .topTrailing) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .fill(
                                                selected
                                                    ? DesignTokens.Colors.accentActive.opacity(0.20)
                                                    : DesignTokens.Colors.operationFill12
                                            )
                                            .frame(width: 56, height: 56)

                                        moreModeGlyph(
                                            for: item,
                                            color: selected
                                                ? DesignTokens.Colors.accentActive
                                                : DesignTokens.Colors.textPrimary
                                        )
                                    }

                                    if item.isDownloadableBadge {
                                        DownloadDotBadge()
                                            .offset(x: 3, y: -3)
                                    }
                                }

                                Text(item.rawValue)
                                    .font(DesignTokens.Typography.miSans(size: 12, weight: selected ? .semibold : .medium))
                                    .foregroundColor(
                                        selected
                                            ? DesignTokens.Colors.accentActive
                                            : DesignTokens.Colors.textPrimary
                                    )
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                    }

                    // 9th item (`code.json` row 3 col 3: "Edit")
                    Button(action: {
                        state.dismissOverlay()
                        state.showTransientBanner("Mode layout locked")
                    }) {
                        VStack(spacing: 8) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(DesignTokens.Colors.operationFill12)
                                    .frame(width: 56, height: 56)
                                EditSquareGlyph(color: DesignTokens.Colors.textPrimary)
                            }
                            Text("Edit")
                                .font(DesignTokens.Typography.miSans(size: 12, weight: .medium))
                                .foregroundColor(DesignTokens.Colors.textPrimary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, DesignTokens.ModeBar.moreModesGridPadding)

                Spacer(minLength: 16)
            }
            .frame(maxWidth: .infinity)
            .frame(height: max(360, totalHeight * 0.50))
            .background(
                TopRoundedSheetShape(topRadius: DesignTokens.Radius.sheetTop)
                    .fill(
                        LinearGradient(
                            colors: [DesignTokens.Colors.surfaceSheetTop, DesignTokens.Colors.surfaceSheet],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .gesture(
                DragGesture(minimumDistance: 20)
                    .onEnded { value in
                        if value.translation.height > 32 {
                            state.dismissOverlay()
                        }
                    }
            )
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
        .ignoresSafeArea(edges: .bottom)
    }

    @ViewBuilder
    private func moreModeGlyph(for mode: CameraMode, color: Color) -> some View {
        switch mode {
        case .pro, .documents, .panorama:
            CamVectorIcon(mode.iconAssetName, size: 28, color: color)
        case .slowMotion:
            SlowMoCirclesGlyph(color: color)
        case .timeLapse:
            CamVectorIcon(DesignTokens.Icons.timerOff, size: 26, color: color)
        case .dualVideo:
            DualScreenGlyph(color: color)
        case .longExposure:
            MotionShutterGlyph(color: color)
        case .aiWatermark:
            CamVectorIcon(DesignTokens.Icons.aiOn, size: 26, color: color)
        default:
            CamVectorIcon(mode.iconAssetName, size: 28, color: color)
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
                    .fill(DesignTokens.Colors.accentActive.opacity(0.85))
                    .frame(height: 1.5)
                CamVectorIcon(
                    DesignTokens.Icons.panoArrow,
                    size: 22,
                    color: DesignTokens.Colors.accentActive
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
                    state.setZoomExpanded(true)
                }
                state.cancelZoomAutoCollapse()
                state.setZoom(pinchBaseZoom * scale)
            }
            .onEnded { _ in
                isPinching = false
                state.scheduleZoomAutoCollapse(delay: 1.0)
            }
    }

    private var viewfinderModeSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 44)
            .onEnded { value in
                guard !state.isRecording, !state.zoomExpanded else { return }
                let dx = value.translation.width
                let dy = value.translation.height
                if dy > 56 && abs(dy) > abs(dx) * 1.4 {
                    state.toggleQuickSettings()
                    return
                }
                if dy < -56 && abs(dy) > abs(dx) * 1.4 {
                    state.openMoreModes()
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

// MARK: - iOS 16.5 Top-Only Continuous Rounded Sheet Shape

private struct TopRoundedSheetShape: Shape {
    let topRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let r = min(topRadius, min(rect.width, rect.height) * 0.5)
        let uiPath = UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: [.topLeft, .topRight],
            cornerRadii: CGSize(width: r, height: r)
        )
        return Path(uiPath.cgPath)
    }
}

// MARK: - Custom Vector Glyphs (Zero SF Symbols)

private struct ExposurePlusMinusGlyph: View {
    let color: Color

    var body: some View {
        ZStack {
            Circle().stroke(color, lineWidth: 1.5).frame(width: 20, height: 20)
            Path { p in
                // Diagonal divider
                p.move(to: CGPoint(x: 6, y: 14))
                p.addLine(to: CGPoint(x: 14, y: 6))
                // Top-left plus
                p.move(to: CGPoint(x: 5.5, y: 7.5))
                p.addLine(to: CGPoint(x: 9.5, y: 7.5))
                p.move(to: CGPoint(x: 7.5, y: 5.5))
                p.addLine(to: CGPoint(x: 7.5, y: 9.5))
                // Bottom-right minus
                p.move(to: CGPoint(x: 10.5, y: 12.5))
                p.addLine(to: CGPoint(x: 14.5, y: 12.5))
            }
            .stroke(color, style: StrokeStyle(lineWidth: 1.35, lineCap: .round))
            .frame(width: 20, height: 20)
        }
    }
}

private struct LensDomeGlyph: View {
    let color: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(color, lineWidth: 1.5)
                .frame(width: 19, height: 19)
            Circle()
                .stroke(color, lineWidth: 1.4)
                .frame(width: 8, height: 8)
            Circle()
                .fill(color)
                .frame(width: 2.5, height: 2.5)
        }
    }
}

private struct SlowMoCirclesGlyph: View {
    let color: Color

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.45), lineWidth: 1.4).frame(width: 18, height: 18).offset(x: -4)
            Circle().stroke(color, lineWidth: 1.6).frame(width: 18, height: 18).offset(x: 4)
        }
    }
}

private struct DualScreenGlyph: View {
    let color: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(color, lineWidth: 1.5)
                .frame(width: 24, height: 18)
            Rectangle()
                .fill(color)
                .frame(width: 1.5, height: 18)
        }
    }
}

private struct MotionShutterGlyph: View {
    let color: Color

    var body: some View {
        ZStack {
            Circle().stroke(color, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2.5])).frame(width: 22, height: 22)
            Circle().fill(color).frame(width: 7, height: 7)
        }
    }
}

private struct EditSquareGlyph: View {
    let color: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(color, lineWidth: 1.5)
                .frame(width: 20, height: 20)
            Path { p in
                p.move(to: CGPoint(x: 8, y: 15))
                p.addLine(to: CGPoint(x: 16, y: 7))
            }
            .stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            .frame(width: 22, height: 22)
        }
    }
}

private struct DownloadDotBadge: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(DesignTokens.Colors.surfaceCircleBtn)
                .frame(width: 16, height: 16)
            Path { p in
                p.move(to: CGPoint(x: 8, y: 4.5))
                p.addLine(to: CGPoint(x: 8, y: 10.5))
                p.move(to: CGPoint(x: 5.5, y: 8.5))
                p.addLine(to: CGPoint(x: 8, y: 11))
                p.addLine(to: CGPoint(x: 10.5, y: 8.5))
            }
            .stroke(DesignTokens.Colors.textPrimary, style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round))
            .frame(width: 16, height: 16)
        }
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
                .stroke(DesignTokens.Colors.accentActive, lineWidth: 1.5)
                .frame(
                    width: DesignTokens.FocusReticle.reticleDiameter,
                    height: DesignTokens.FocusReticle.reticleDiameter
                )
                .overlay(
                    Circle()
                        .fill(DesignTokens.Colors.accentActive.opacity(0.85))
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
                        .foregroundColor(DesignTokens.Colors.accentActive)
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
                        Text("Captured photos appear here and are saved automatically to Photos.")
                            .font(DesignTokens.Typography.miSans(size: 13, weight: .regular))
                            .foregroundColor(DesignTokens.Colors.textSecondary)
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
                                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.thumbnail, style: .continuous))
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
                        .foregroundColor(DesignTokens.Colors.accentActive)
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
                    row("Max Main Zoom", "\(Int(state.capabilities.maxZoom))×")
                    row("Endpoint", state.capabilities.diagnosticsEndpoint)
                }

                Section(header: Text("Viewfinder").font(DesignTokens.Typography.miSans(size: 12, weight: .medium))) {
                    Toggle("Rule-of-Thirds Grid", isOn: $state.gridEnabled)
                    Toggle("AI Scene Detection", isOn: $state.aiEnabled)
                    Toggle("Watermark", isOn: $state.watermarkEnabled)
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
                        .foregroundColor(DesignTokens.Colors.accentActive)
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
