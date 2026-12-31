import SwiftUI

/// Authentic HyperOS 2 minimal Top Bar (`MainTopBarLayout`):
/// Left: Flash + HDR (frameless clean glyphs/labels)
/// Center: `MenuIndicatorView` downward chevron pill (toggles Top Menu sheet)
/// Right: AI scene icon + Timer/Quick action
public struct TopControlBar: View {
    @ObservedObject var state: CameraState

    public init(state: CameraState) {
        self.state = state
    }

    public var body: some View {
        ZStack {
            HStack(spacing: 0) {
                // Left cluster: Flash + HDR (or EIS in video)
                HStack(spacing: 18) {
                    Button(action: { state.cycleFlash() }) {
                        Image(systemName: state.flashMode.systemImage)
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(state.flashMode.isActive ? CamTheme.accentYellow : CamTheme.textPrimary)
                            .frame(width: 34, height: 34)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Flash \(state.flashMode.label)")

                    if state.mode.supportsHDR {
                        Button(action: { state.cycleHDR() }) {
                            hdrGlyph
                                .frame(minWidth: 34, minHeight: 34)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("HDR \(state.hdrMode.rawValue)")
                    } else if state.mode.isVideoMode {
                        Button(action: { state.cycleAspectOrVideoQuality() }) {
                            Text(state.videoQuality.rawValue)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(CamTheme.textPrimary)
                                .frame(minHeight: 34)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer()

                // Right cluster: AI + Aspect/Timer quick indicator
                HStack(spacing: 18) {
                    Button(action: { state.toggleAI() }) {
                        ZStack {
                            Text("AI")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundColor(state.aiEnabled ? CamTheme.accentYellow : CamTheme.textPrimary)
                            if state.aiEnabled {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .stroke(CamTheme.accentYellow, lineWidth: 1.2)
                                    .frame(width: 24, height: 18)
                            }
                        }
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(state.aiEnabled ? "AI On" : "AI Off")

                    Button(action: { state.cycleTimer() }) {
                        HStack(spacing: 2) {
                            Image(systemName: "timer")
                                .font(.system(size: 17, weight: .medium))
                            if state.timerDuration != .off {
                                Text(state.timerDuration.label)
                                    .font(.system(size: 11, weight: .bold))
                            }
                        }
                        .foregroundColor(state.timerDuration != .off ? CamTheme.accentYellow : CamTheme.textPrimary)
                        .frame(minWidth: 34, minHeight: 34)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Timer \(state.timerDuration.label)")
                }
            }
            .padding(.horizontal, 18)

            // Exact center: HyperOS MenuIndicatorView chevron pill
            Button(action: {
                withAnimation(CamTheme.quickAnimation) {
                    state.isTopDrawerExpanded.toggle()
                }
            }) {
                ZStack {
                    Capsule()
                        .fill(state.isTopDrawerExpanded ? CamTheme.operationPillBg : Color.clear)
                        .frame(width: 36, height: 22)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(state.isTopDrawerExpanded ? CamTheme.accentYellow : CamTheme.textPrimary)
                        .rotationEffect(.degrees(state.isTopDrawerExpanded ? 180 : 0))
                        .animation(CamTheme.quickAnimation, value: state.isTopDrawerExpanded)
                }
                .frame(width: 44, height: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Camera quick menu")
        }
        .frame(height: 48)
        .background(CamTheme.canvasBlack)
    }

    private var hdrGlyph: some View {
        HStack(spacing: 2) {
            Text("HDR")
                .font(.system(size: 12.5, weight: .bold))
                .strikethrough(state.hdrMode == .off, color: CamTheme.textMuted)
                .foregroundColor(
                    state.hdrMode == .on
                        ? CamTheme.accentYellow
                        : (state.hdrMode == .auto ? CamTheme.textPrimary : CamTheme.textMuted)
                )
            if state.hdrMode == .auto {
                Text("A")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor(CamTheme.accentYellow)
                    .baselineOffset(4)
            }
        }
    }
}

/// HyperOS 2 Top Expandable Menu Sheet (`top_menu` with 32pt bottom radius, `SlideSwitchButton`
/// for Aspect Ratio / Video Quality, 4-column `72x76` control grid, and bottom drag handle).
public struct TopMenuSheet: View {
    @ObservedObject var state: CameraState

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
        VStack(spacing: 16) {
            // Segmented SlideSwitchButton (f_6.xml: 40pt tall, 24pt horizontal inset)
            if state.mode.isVideoMode {
                videoQualitySwitch
            } else {
                aspectRatioSwitch
            }

            // 4-column HyperOS extra_tootle_layout grid
            LazyVGrid(columns: columns, spacing: 14) {
                menuTile(
                    icon: "timer",
                    title: state.timerDuration == .off ? "Timer" : "Timer \(state.timerDuration.label)",
                    active: state.timerDuration != .off
                ) {
                    state.cycleTimer()
                }

                menuTile(
                    icon: "grid",
                    title: "Gridlines",
                    active: state.gridEnabled
                ) {
                    state.toggleGrid()
                }

                if state.capabilities.supportsMacroLens && state.position == .rear {
                    menuTile(
                        icon: "camera.macro",
                        title: "Macro",
                        active: state.lens == .macro
                    ) {
                        state.toggleMacroLens()
                    }
                }

                menuTile(
                    icon: "sparkles",
                    title: "AI Camera",
                    active: state.aiEnabled
                ) {
                    state.toggleAI()
                }

                if state.mode.supportsProControls && state.capabilities.supportsRaw10 {
                    menuTile(
                        icon: "doc.plaintext",
                        title: "RAW10",
                        active: state.proParams.rawCaptureEnabled
                    ) {
                        state.toggleRawCapture()
                    }
                }

                menuTile(
                    icon: "gearshape",
                    title: "Settings",
                    active: false
                ) {
                    withAnimation(CamTheme.quickAnimation) {
                        state.isTopDrawerExpanded = false
                    }
                    state.showSettingsSheet = true
                }
            }
            .padding(.horizontal, 16)

            // MenuProgressIndicatorView (38x4pt rounded drag bar)
            Capsule()
                .fill(Color.white.opacity(0.28))
                .frame(width: 38, height: 4)
                .padding(.top, 2)
                .padding(.bottom, 10)
        }
        .padding(.top, 14)
        .frame(maxWidth: .infinity)
        .background(
            TopMenuRoundedShape(bottomRadius: 28)
                .fill(CamTheme.topMenuSurface)
        )
        .overlay(
            TopMenuRoundedShape(bottomRadius: 28)
                .stroke(CamTheme.hairline, lineWidth: 0.5)
        )
        .gesture(
            DragGesture(minimumDistance: 16)
                .onEnded { value in
                    if value.translation.height < -24 {
                        withAnimation(CamTheme.quickAnimation) {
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
                    withAnimation(CamTheme.quickAnimation) {
                        state.aspectRatio = ratio
                    }
                }) {
                    Text(ratio.rawValue)
                        .font(.system(size: 13, weight: selected ? .semibold : .medium))
                        .foregroundColor(selected ? CamTheme.canvasBlack : CamTheme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(
                            Capsule()
                                .fill(selected ? CamTheme.textPrimary : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(CamTheme.operationPillBg))
        .padding(.horizontal, 24)
    }

    private var videoQualitySwitch: some View {
        HStack(spacing: 0) {
            ForEach(VideoQualityPreset.allCases, id: \.self) { preset in
                let selected = (state.videoQuality == preset)
                Button(action: {
                    withAnimation(CamTheme.quickAnimation) {
                        state.videoQuality = preset
                    }
                }) {
                    Text(preset.rawValue)
                        .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                        .foregroundColor(selected ? CamTheme.canvasBlack : CamTheme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(
                            Capsule()
                                .fill(selected ? CamTheme.textPrimary : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(CamTheme.operationPillBg))
        .padding(.horizontal, 24)
    }

    private func menuTile(
        icon: String,
        title: String,
        active: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(active ? CamTheme.accentYellow.opacity(0.18) : CamTheme.operationPillBg)
                        .frame(width: 56, height: 38)
                    Image(systemName: icon)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(active ? CamTheme.accentYellow : CamTheme.textPrimary)
                }
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(active ? CamTheme.accentYellow : CamTheme.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Custom shape rounding only the bottom corners (pure iOS 16.5 Path implementation).
private struct TopMenuRoundedShape: Shape {
    let bottomRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let r = min(bottomRadius, min(rect.width, rect.height) * 0.5)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addArc(
            center: CGPoint(x: rect.maxX - r, y: rect.maxY - r),
            radius: r,
            startAngle: .degrees(0),
            endAngle: .degrees(90),
            clockwise: false
        )
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addArc(
            center: CGPoint(x: rect.minX + r, y: rect.maxY - r),
            radius: r,
            startAngle: .degrees(90),
            endAngle: .degrees(180),
            clockwise: false
        )
        p.closeSubpath()
        return p
    }
}
