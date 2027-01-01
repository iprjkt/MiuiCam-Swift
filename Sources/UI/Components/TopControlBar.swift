import SwiftUI

/// Compact `#000000` top status strip with trailing `#00E676` camera privacy dot (`code.json` statusBar).
public struct CameraStatusBar: View {
    @ObservedObject var state: CameraState

    public init(state: CameraState) {
        self.state = state
    }

    public var body: some View {
        HStack {
            Spacer()
            if state.isSessionActive {
                Circle()
                    .fill(DesignTokens.Colors.privacyDot)
                    .frame(width: 7, height: 7)
                    .accessibilityLabel("Camera active")
            }
        }
        .padding(.horizontal, DesignTokens.TopBar.horizontalPadding)
        .frame(height: DesignTokens.TopBar.statusStripHeight)
        .background(DesignTokens.Colors.canvasBlack)
    }
}

/// HyperOS Camera v1.1.0 Top Bar (`code.json` topBar):
/// - Leading: Flash toggle (`cam_flash_*`)
/// - Center: Quick Settings chevron (`cam_menu_chevron`, `#FFFFFF` down / `#FFC107` up when open)
/// - Trailing: Bold plain-text `videoSpecBadge` (`1080` `30`) visible in video modes
public struct TopControlBar: View {
    @ObservedObject var state: CameraState

    public init(state: CameraState) {
        self.state = state
    }

    public var body: some View {
        ZStack {
            HStack(spacing: 0) {
                // Leading: Flash toggle
                Button(action: { state.cycleFlash() }) {
                    CamVectorIcon(
                        state.flashMode.iconAssetName,
                        size: DesignTokens.TopBar.iconBoxSize,
                        color: state.flashMode.isActive
                            ? DesignTokens.Colors.accentActive
                            : DesignTokens.Colors.textPrimary
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Flash \(state.flashMode.label)")

                Spacer()

                // Trailing: Video resolution & fps badge (visible in video modes)
                if state.mode.isVideoMode {
                    Button(action: { state.cycleAspectOrVideoQuality() }) {
                        HStack(spacing: 6) {
                            Text(state.videoQuality.resolutionText)
                                .font(DesignTokens.Typography.miSans(size: 13.5, weight: .bold, monospacedDigits: true))
                            Text(state.videoQuality.fpsText)
                                .font(DesignTokens.Typography.miSans(size: 13.5, weight: .bold, monospacedDigits: true))
                        }
                        .foregroundColor(DesignTokens.Colors.textPrimary)
                        .frame(minWidth: DesignTokens.TopBar.iconBoxSize, minHeight: DesignTokens.TopBar.iconBoxSize)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Video quality \(state.videoQuality.rawValue)")
                } else {
                    Color.clear
                        .frame(width: DesignTokens.TopBar.iconBoxSize, height: DesignTokens.TopBar.iconBoxSize)
                }
            }
            .padding(.horizontal, DesignTokens.TopBar.horizontalPadding)

            // Exact center: Quick Settings toggle chevron
            Button(action: { state.toggleQuickSettings() }) {
                CamVectorIcon(
                    DesignTokens.Icons.menuChevron,
                    size: DesignTokens.TopBar.menuChevronSize,
                    color: state.activeOverlay == .quickSettings
                        ? DesignTokens.Colors.accentActive
                        : DesignTokens.Colors.textPrimary
                )
                .rotationEffect(.degrees(state.activeOverlay == .quickSettings ? 180 : 0))
                .animation(DesignTokens.Motion.controlToggle, value: state.activeOverlay)
                .frame(width: DesignTokens.TopBar.iconBoxSize, height: DesignTokens.TopBar.iconBoxSize)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Quick settings")
        }
        .frame(height: DesignTokens.TopBar.height)
        .background(DesignTokens.Colors.canvasBlack)
    }
}

/// Floating Quick Settings Card (`code.json` overlays.quickSettings):
/// - `surfaceSheet` (`rgba(24,24,24,0.92)`), `cornerRadius: 24`
/// - 3-column grid with exact 10 items in rows 1..4:
///   HDR, AI Camera, Aspect ratio, Timer, Timed burst, Tilt-shift, Watermark, Live moments, Macro, Settings.
public struct QuickSettingsFloatingCard: View {
    @ObservedObject var state: CameraState

    public init(state: CameraState) {
        self.state = state
    }

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    public var body: some View {
        VStack(spacing: 18) {
            LazyVGrid(columns: columns, spacing: 20) {
                // Row 1
                pdfTile(
                    icon: state.hdrMode.iconAssetName,
                    label: "HDR",
                    active: state.hdrMode.isActive
                ) { state.cycleHDR() }

                pdfTile(
                    icon: state.aiEnabled ? DesignTokens.Icons.aiOn : DesignTokens.Icons.aiOff,
                    label: "AI Camera",
                    active: state.aiEnabled
                ) { state.toggleAI() }

                customTile(label: "Aspect ratio", active: false) {
                    AspectRatioGlyph(label: state.aspectRatio.rawValue, color: DesignTokens.Colors.textPrimary)
                } action: { state.cycleAspectRatio() }

                // Row 2
                pdfTile(
                    icon: state.timerDuration.iconAssetName,
                    label: state.timerDuration == .off ? "Timer" : "Timer \(state.timerDuration.label)",
                    active: state.timerDuration != .off
                ) { state.cycleTimer() }

                customTile(label: "Timed burst", active: state.timedBurstEnabled) {
                    TimedBurstGlyph(color: state.timedBurstEnabled ? DesignTokens.Colors.accentActive : DesignTokens.Colors.textPrimary)
                } action: { state.toggleTimedBurst() }

                customTile(label: "Tilt-shift", active: state.tiltShiftEnabled) {
                    TiltShiftGlyph(color: state.tiltShiftEnabled ? DesignTokens.Colors.accentActive : DesignTokens.Colors.textPrimary)
                } action: { state.toggleTiltShift() }

                // Row 3
                customTile(label: "Watermark", active: state.watermarkEnabled) {
                    WatermarkGlyph(color: state.watermarkEnabled ? DesignTokens.Colors.accentActive : DesignTokens.Colors.textPrimary)
                } action: { state.toggleWatermark() }

                customTile(label: "Live moments", active: state.liveMomentsEnabled) {
                    LiveMomentsGlyph(color: state.liveMomentsEnabled ? DesignTokens.Colors.accentActive : DesignTokens.Colors.textPrimary)
                } action: { state.toggleLiveMoments() }

                pdfTile(
                    icon: DesignTokens.Icons.macro,
                    label: "Macro",
                    active: state.lens == .macro
                ) { state.toggleMacroLens() }

                // Row 4
                pdfTile(
                    icon: DesignTokens.Icons.settings,
                    label: "Settings",
                    active: false
                ) {
                    state.dismissOverlay()
                    state.showSettingsSheet = true
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 24)
            .padding(.bottom, 22)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.quickSettingsCard, style: .continuous)
                .fill(DesignTokens.Colors.surfaceSheet)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.quickSettingsCard, style: .continuous)
                .stroke(DesignTokens.Colors.hairlineWhite15, lineWidth: 0.5)
        )
        .padding(.horizontal, 12)
        .gesture(
            DragGesture(minimumDistance: 20)
                .onEnded { value in
                    if value.translation.height < -24 {
                        state.dismissOverlay()
                    }
                }
        )
    }

    private func pdfTile(
        icon: String,
        label: String,
        active: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                CamVectorIcon(
                    icon,
                    size: 32,
                    color: active ? DesignTokens.Colors.accentActive : DesignTokens.Colors.textPrimary
                )
                .frame(width: 44, height: 44)

                Text(label)
                    .font(DesignTokens.Typography.topMenuTile)
                    .foregroundColor(active ? DesignTokens.Colors.accentActive : DesignTokens.Colors.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func customTile<Glyph: View>(
        label: String,
        active: Bool,
        @ViewBuilder glyph: () -> Glyph,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                glyph()
                    .frame(width: 44, height: 44)

                Text(label)
                    .font(DesignTokens.Typography.topMenuTile)
                    .foregroundColor(active ? DesignTokens.Colors.accentActive : DesignTokens.Colors.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Clean HyperOS Vector Glyphs (Zero SF Symbols)

private struct AspectRatioGlyph: View {
    let label: String
    let color: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .stroke(color, lineWidth: 1.5)
                .frame(width: 28, height: 22)
            Text(label)
                .font(DesignTokens.Typography.miSans(size: 9.5, weight: .semibold, monospacedDigits: true))
                .foregroundColor(color)
        }
    }
}

private struct TimedBurstGlyph: View {
    let color: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(color.opacity(0.65), lineWidth: 1.3)
                .frame(width: 18, height: 18)
                .offset(x: 4, y: -3)
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(color, lineWidth: 1.5)
                .frame(width: 18, height: 18)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(DesignTokens.Colors.surfaceSheet))
                .offset(x: -2, y: 2)
            Path { p in
                p.move(to: CGPoint(x: 16, y: 18))
                p.addLine(to: CGPoint(x: 16, y: 24))
                p.addLine(to: CGPoint(x: 20, y: 24))
            }
            .stroke(color, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 32, height: 32)
    }
}

private struct TiltShiftGlyph: View {
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 3) {
                ForEach(0..<4, id: \.self) { _ in
                    Circle().fill(color.opacity(0.55)).frame(width: 2.5, height: 2.5)
                }
            }
            Rectangle().fill(color).frame(width: 22, height: 1.5)
            Rectangle().fill(color).frame(width: 22, height: 1.5)
            HStack(spacing: 3) {
                ForEach(0..<4, id: \.self) { _ in
                    Circle().fill(color.opacity(0.55)).frame(width: 2.5, height: 2.5)
                }
            }
        }
    }
}

private struct WatermarkGlyph: View {
    let color: Color

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(color, lineWidth: 1.5)
                .frame(width: 24, height: 22)
            HStack(spacing: 2) {
                Circle().fill(color).frame(width: 3, height: 3)
                Rectangle().fill(color).frame(width: 9, height: 1.5)
            }
            .padding(4)
        }
    }
}

private struct LiveMomentsGlyph: View {
    let color: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(color, style: StrokeStyle(lineWidth: 1.4, dash: [2.5, 2.5]))
                .frame(width: 24, height: 24)
            Circle()
                .stroke(color, lineWidth: 1.5)
                .frame(width: 15, height: 15)
            Circle()
                .fill(color)
                .frame(width: 5, height: 5)
        }
    }
}
