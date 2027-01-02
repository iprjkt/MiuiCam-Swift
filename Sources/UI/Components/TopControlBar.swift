import SwiftUI

/// Compact top status strip with trailing `#00E676` camera privacy dot (`code.json` statusBar).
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
        .background(state.aspectRatio == .full ? Color.clear : DesignTokens.Colors.canvasBlack)
    }
}

/// HyperOS Camera v1.1.0 Top Bar:
/// - Leading: Flash toggle (`cam_flash_*`)
/// - Center: Quick Settings chevron (`cam_menu_chevron`, `#FFFFFF` down / `#FFC107` up when open)
/// - Trailing: Bold plain-text `videoSpecBadge` (`1080` `30`) fading smoothly in Video modes
public struct TopControlBar: View {
    @ObservedObject var state: CameraState

    public init(state: CameraState) {
        self.state = state
    }

    public var body: some View {
        ZStack {
            HStack(spacing: 0) {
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

                ZStack {
                    if state.mode.isVideoMode && !state.isSwitchingMode {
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
                        .transition(.opacity)
                        .accessibilityLabel("Video quality \(state.videoQuality.rawValue)")
                    }
                }
                .frame(minWidth: DesignTokens.TopBar.iconBoxSize, minHeight: DesignTokens.TopBar.iconBoxSize)
                .animation(DesignTokens.Motion.blurReveal, value: state.mode.isVideoMode && !state.isSwitchingMode)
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
        .background(state.aspectRatio == .full ? Color.clear : DesignTokens.Colors.canvasBlack)
    }
}

/// Floating Quick Settings Card matching authentic HyperOS Camera screenshot:
/// - Frosted dark glass card (`cornerRadius: 24`) via `HyperOSGlassSurface` (`enableLiveBlur` flag)
/// - 3-column grid of 56pt circular dark icon buttons using 100% authentic `MiuiCamera.apk` SVG/PDF icons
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
        VStack(spacing: 0) {
            LazyVGrid(columns: columns, spacing: 22) {
                // Row 1: HDR, AI Camera, Aspect ratio
                tile(
                    icon: state.hdrMode.iconAssetName,
                    label: "HDR",
                    active: state.hdrMode.isActive
                ) { state.cycleHDR() }

                tile(
                    icon: state.aiEnabled ? DesignTokens.Icons.aiOn : DesignTokens.Icons.aiOff,
                    label: "AI Camera",
                    active: state.aiEnabled
                ) { state.toggleAI() }

                tile(
                    icon: state.aspectRatio.iconAssetName,
                    label: "Aspect ratio",
                    active: false
                ) { state.cycleAspectRatio() }

                // Row 2: Timer, Timed burst, Tilt-shift
                tile(
                    icon: state.timerDuration.iconAssetName,
                    label: state.timerDuration == .off ? "Timer" : "Timer \(state.timerDuration.label)",
                    active: state.timerDuration != .off
                ) { state.cycleTimer() }

                tile(
                    icon: DesignTokens.Icons.timedBurst,
                    label: "Timed burst",
                    active: state.timedBurstEnabled
                ) { state.toggleTimedBurst() }

                tile(
                    icon: state.tiltShiftEnabled ? DesignTokens.Icons.tiltOn : DesignTokens.Icons.tiltOff,
                    label: "Tilt-shift",
                    active: state.tiltShiftEnabled
                ) { state.toggleTiltShift() }

                // Row 3: Watermark, Live moments, Macro
                tile(
                    icon: DesignTokens.Icons.watermark,
                    label: "Watermark",
                    active: state.watermarkEnabled
                ) { state.toggleWatermark() }

                tile(
                    icon: DesignTokens.Icons.livePhoto,
                    label: "Live moments",
                    active: state.liveMomentsEnabled
                ) { state.toggleLiveMoments() }

                tile(
                    icon: DesignTokens.Icons.macro,
                    label: "Macro",
                    active: state.lens == .macro
                ) { state.toggleMacroLens() }

                // Row 4: Settings
                tile(
                    icon: DesignTokens.Icons.settings,
                    label: "Settings",
                    active: false
                ) {
                    state.dismissOverlay()
                    state.showSettingsSheet = true
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 26)
            .padding(.bottom, 26)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .background(
            HyperOSGlassSurface(
                shape: RoundedRectangle(cornerRadius: DesignTokens.Radius.quickSettingsCard, style: .continuous),
                enableLiveBlur: state.enableLiveBlur,
                material: .thinMaterial,
                darkTintOpacity: 0.46,
                fallbackColor: DesignTokens.Colors.surfaceSheet
            )
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.quickSettingsCard, style: .continuous)
                .stroke(DesignTokens.Colors.hairlineWhite15, lineWidth: 0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.quickSettingsCard, style: .continuous))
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

    private func tile(
        icon: String,
        label: String,
        active: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(DesignTokens.Colors.sheetCircleTile)
                        .frame(
                            width: DesignTokens.TopMenu.tileCircleSize,
                            height: DesignTokens.TopMenu.tileCircleSize
                        )

                    CamVectorIcon(
                        icon,
                        size: 32,
                        color: active ? DesignTokens.Colors.accentActive : DesignTokens.Colors.textPrimary
                    )
                }

                Text(label)
                    .font(DesignTokens.Typography.topMenuTile)
                    .foregroundColor(active ? DesignTokens.Colors.accentActive : DesignTokens.Colors.textPrimary.opacity(0.90))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
