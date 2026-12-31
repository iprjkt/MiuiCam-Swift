import SwiftUI

/// Strict 1:1 HyperOS 2 Top Bar (`layout/f_9.xml` `MainTopBarLayout`):
/// - Left: Flash (`cam_flash_*`) + HDR (`cam_hdr_*`, or MiSans video resolution in Video mode)
/// - Exact Center: HyperOS curved stroke chevron (`cam_menu_chevron` from `anim_top_config_menu_collapsed.json`)
/// - Right: AI (`cam_ai_*`) + Timer (`cam_timer_*`)
/// Zero SF Symbols; every dimension & font weight backed by `DesignTokens` + MiSans.
public struct TopControlBar: View {
    @ObservedObject var state: CameraState

    public init(state: CameraState) {
        self.state = state
    }

    public var body: some View {
        ZStack {
            HStack(spacing: 0) {
                // Left cluster: Flash + HDR (or Video quality)
                HStack(spacing: DesignTokens.TopBar.itemSpacing) {
                    Button(action: { state.cycleFlash() }) {
                        CamVectorIcon(
                            state.flashMode.iconAssetName,
                            size: DesignTokens.TopBar.iconBoxSize,
                            color: state.flashMode.isActive
                                ? DesignTokens.Colors.accentYellow
                                : DesignTokens.Colors.textPrimary
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Flash \(state.flashMode.label)")

                    if state.mode.supportsHDR {
                        Button(action: { state.cycleHDR() }) {
                            CamVectorIcon(
                                state.hdrMode.iconAssetName,
                                size: DesignTokens.TopBar.iconBoxSize,
                                color: state.hdrMode == .on
                                    ? DesignTokens.Colors.accentYellow
                                    : DesignTokens.Colors.textPrimary
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("HDR \(state.hdrMode.rawValue)")
                    } else if state.mode.isVideoMode {
                        Button(action: { state.cycleAspectOrVideoQuality() }) {
                            Text(state.videoQuality.rawValue)
                                .font(DesignTokens.Typography.miSans(size: 12.5, weight: .semibold, monospacedDigits: true))
                                .foregroundColor(DesignTokens.Colors.textPrimary)
                                .frame(minWidth: DesignTokens.TopBar.iconBoxSize, minHeight: DesignTokens.TopBar.iconBoxSize)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer()

                // Right cluster: AI + Timer
                HStack(spacing: DesignTokens.TopBar.itemSpacing) {
                    Button(action: { state.toggleAI() }) {
                        CamVectorIcon(
                            state.aiEnabled ? DesignTokens.Icons.aiOn : DesignTokens.Icons.aiOff,
                            size: DesignTokens.TopBar.iconBoxSize,
                            color: state.aiEnabled
                                ? DesignTokens.Colors.accentYellow
                                : DesignTokens.Colors.textPrimary
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(state.aiEnabled ? "AI On" : "AI Off")

                    Button(action: { state.cycleTimer() }) {
                        CamVectorIcon(
                            state.timerDuration.iconAssetName,
                            size: DesignTokens.TopBar.iconBoxSize,
                            color: state.timerDuration != .off
                                ? DesignTokens.Colors.accentYellow
                                : DesignTokens.Colors.textPrimary
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Timer \(state.timerDuration.label)")
                }
            }
            .padding(.horizontal, DesignTokens.TopBar.horizontalPadding)

            // Exact center: HyperOS MenuIndicatorView curved chevron
            Button(action: {
                withAnimation(state.isTopDrawerExpanded ? DesignTokens.Motion.sheetExit : DesignTokens.Motion.sheetEnter) {
                    state.isTopDrawerExpanded.toggle()
                }
            }) {
                CamVectorIcon(
                    DesignTokens.Icons.menuChevron,
                    size: DesignTokens.TopBar.menuChevronSize,
                    color: state.isTopDrawerExpanded
                        ? DesignTokens.Colors.accentYellow
                        : DesignTokens.Colors.textPrimary
                )
                .rotationEffect(.degrees(state.isTopDrawerExpanded ? 180 : 0))
                .animation(DesignTokens.Motion.controlToggle, value: state.isTopDrawerExpanded)
                .frame(width: DesignTokens.TopBar.iconBoxSize, height: DesignTokens.TopBar.iconBoxSize)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Camera quick menu")
        }
        .frame(height: DesignTokens.TopBar.height)
        .background(DesignTokens.Colors.canvasBlack)
    }
}

/// Strict 1:1 HyperOS 2 Top Expandable Menu Sheet (`layout/f_d.xml` + `f_6.xml` + `f_8.xml`):
/// - `36pt` continuous bottom squircle radius (`dimen/efo`)
/// - `SlideSwitchButton` (`40pt` tall, `30pt` horizontal margin, `4pt` inset, `14pt` MiSans)
/// - 4-column `72x78pt` tile grid (`40pt` icon box, `16pt` MIUIX squircle, `8pt` padding, `11pt` MiSans `#7AFFFFFF`)
/// - `38x5pt` bottom `MenuProgressIndicatorView` grabber bar
public struct TopMenuSheet: View {
    @ObservedObject var state: CameraState
    @Namespace private var switchNamespace

    public init(state: CameraState) {
        self.state = state
    }

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    public var body: some View {
        VStack(spacing: 14) {
            // Segmented SlideSwitchButton (ref: layout/f_6.xml)
            Group {
                if state.mode.isVideoMode {
                    videoQualitySwitch
                } else {
                    aspectRatioSwitch
                }
            }
            .frame(height: DesignTokens.TopMenu.aspectRowHeight)

            // 4-column HyperOS extra_tootle_layout grid (ref: layout/f_8.xml)
            LazyVGrid(columns: columns, spacing: 12) {
                menuTile(
                    icon: state.timerDuration.iconAssetName,
                    title: state.timerDuration == .off ? "Timer" : "Timer \(state.timerDuration.label)",
                    active: state.timerDuration != .off
                ) {
                    state.cycleTimer()
                }

                menuTile(
                    icon: state.gridEnabled ? DesignTokens.Icons.gridOn : DesignTokens.Icons.gridOff,
                    title: "Gridlines",
                    active: state.gridEnabled
                ) {
                    state.toggleGrid()
                }

                if state.capabilities.supportsMacroLens && state.position == .rear {
                    menuTile(
                        icon: DesignTokens.Icons.macro,
                        title: "Macro",
                        active: state.lens == .macro
                    ) {
                        state.toggleMacroLens()
                    }
                }

                menuTile(
                    icon: state.aiEnabled ? DesignTokens.Icons.aiOn : DesignTokens.Icons.aiOff,
                    title: "AI Camera",
                    active: state.aiEnabled
                ) {
                    state.toggleAI()
                }

                if state.mode.supportsProControls && state.capabilities.supportsRaw10 {
                    menuTile(
                        icon: DesignTokens.Icons.raw,
                        title: "RAW10",
                        active: state.proParams.rawCaptureEnabled
                    ) {
                        state.toggleRawCapture()
                    }
                }

                menuTile(
                    icon: DesignTokens.Icons.settings,
                    title: "Settings",
                    active: false
                ) {
                    withAnimation(DesignTokens.Motion.sheetExit) {
                        state.isTopDrawerExpanded = false
                    }
                    state.showSettingsSheet = true
                }
            }
            .padding(.horizontal, DesignTokens.TopBar.horizontalPadding)

            // MenuProgressIndicatorView (ref: layout/f_d.xml 38x5dp)
            Capsule()
                .fill(DesignTokens.Colors.handleWhite30)
                .frame(
                    width: DesignTokens.TopMenu.progressIndicatorWidth,
                    height: DesignTokens.TopMenu.progressIndicatorHeight
                )
                .padding(.top, 2)
                .padding(.bottom, 12)
        }
        .padding(.top, 8)
        .frame(maxWidth: .infinity)
        .background(
            TopMenuSquircleShape(bottomRadius: DesignTokens.TopMenu.sheetBottomCornerRadius)
                .fill(DesignTokens.Colors.topMenuSheetSurface)
        )
        .overlay(
            TopMenuSquircleShape(bottomRadius: DesignTokens.TopMenu.sheetBottomCornerRadius)
                .stroke(DesignTokens.Colors.hairlineWhite15, lineWidth: 0.5)
        )
        .gesture(
            DragGesture(minimumDistance: 16)
                .onEnded { value in
                    if value.translation.height < -24 {
                        withAnimation(DesignTokens.Motion.sheetExit) {
                            state.isTopDrawerExpanded = false
                        }
                    }
                }
        )
    }

    private var aspectRatioSwitch: some View {
        HStack(spacing: 0) {
            ForEach(CameraAspectRatio.allCases, id: \.self) { ratio in
                let selected = (state.aspectRatio == ratio)
                Button(action: {
                    withAnimation(DesignTokens.Motion.zoomSnap) {
                        state.aspectRatio = ratio
                    }
                }) {
                    ZStack {
                        if selected {
                            Capsule()
                                .fill(DesignTokens.Colors.textPrimary)
                                .matchedGeometryEffect(id: "aspectActive", in: switchNamespace)
                        }
                        Text(ratio.rawValue)
                            .font(DesignTokens.Typography.topMenuSwitch)
                            .foregroundColor(
                                selected
                                    ? DesignTokens.Colors.zoomDigitOnLight
                                    : DesignTokens.Colors.textPrimary
                            )
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: DesignTokens.TopMenu.aspectSwitchHeight - DesignTokens.TopMenu.aspectSwitchInset * 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(DesignTokens.TopMenu.aspectSwitchInset)
        .frame(height: DesignTokens.TopMenu.aspectSwitchHeight)
        .background(Capsule().fill(DesignTokens.Colors.operationFill12))
        .padding(.horizontal, DesignTokens.TopMenu.aspectSwitchHorizontalMargin)
    }

    private var videoQualitySwitch: some View {
        HStack(spacing: 0) {
            ForEach(VideoQualityPreset.allCases, id: \.self) { preset in
                let selected = (state.videoQuality == preset)
                Button(action: {
                    withAnimation(DesignTokens.Motion.zoomSnap) {
                        state.videoQuality = preset
                    }
                }) {
                    ZStack {
                        if selected {
                            Capsule()
                                .fill(DesignTokens.Colors.textPrimary)
                                .matchedGeometryEffect(id: "videoQualityActive", in: switchNamespace)
                        }
                        Text(preset.rawValue)
                            .font(DesignTokens.Typography.miSans(size: 13, weight: .medium, monospacedDigits: true))
                            .foregroundColor(
                                selected
                                    ? DesignTokens.Colors.zoomDigitOnLight
                                    : DesignTokens.Colors.textPrimary
                            )
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: DesignTokens.TopMenu.aspectSwitchHeight - DesignTokens.TopMenu.aspectSwitchInset * 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(DesignTokens.TopMenu.aspectSwitchInset)
        .frame(height: DesignTokens.TopMenu.aspectSwitchHeight)
        .background(Capsule().fill(DesignTokens.Colors.operationFill12))
        .padding(.horizontal, DesignTokens.TopMenu.aspectSwitchHorizontalMargin)
    }

    private func menuTile(
        icon: String,
        title: String,
        active: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: DesignTokens.TopMenu.tileLabelTopPadding) {
                ZStack {
                    RoundedRectangle(
                        cornerRadius: DesignTokens.TopMenu.tileCornerRadius,
                        style: .continuous
                    )
                    .fill(
                        active
                            ? DesignTokens.Colors.accentYellow.opacity(0.18)
                            : DesignTokens.Colors.operationFill12
                    )
                    .frame(
                        width: DesignTokens.TopMenu.tileWidth - 8,
                        height: DesignTokens.TopMenu.tileIconCapsuleHeight
                    )

                    CamVectorIcon(
                        icon,
                        size: 32,
                        color: active
                            ? DesignTokens.Colors.accentYellow
                            : DesignTokens.Colors.textPrimary
                    )
                }

                Text(title)
                    .font(DesignTokens.Typography.topMenuTile)
                    .foregroundColor(
                        active
                            ? DesignTokens.Colors.accentYellow
                            : DesignTokens.Colors.textMuted48
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: DesignTokens.TopMenu.tileHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Pure iOS 16.5 bottom-only continuous rounded corner shape matching `top_menu_blur` (`dimen/efo = 36dp`).
private struct TopMenuSquircleShape: Shape {
    let bottomRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let r = min(bottomRadius, min(rect.width, rect.height) * 0.5)
        let uiPath = UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: [.bottomLeft, .bottomRight],
            cornerRadii: CGSize(width: r, height: r)
        )
        return Path(uiPath.cgPath)
    }
}
