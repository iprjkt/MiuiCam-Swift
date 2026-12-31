import SwiftUI

/// Top 6-slot HyperOS/MIUI Camera control bar + inline expandable quick-options tray.
public struct TopControlBar: View {
    @ObservedObject var state: CameraState

    public init(state: CameraState) {
        self.state = state
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                // 1. Flash / Torch
                topIconButton(
                    systemName: state.flashMode.systemImage,
                    active: state.flashMode.isActive,
                    accessibilityLabel: "Flash \(state.flashMode.label)"
                ) {
                    state.cycleFlash()
                }

                Spacer(minLength: 4)

                // 2. HDR (in photo-family modes) or Recording indicator placeholder
                if state.mode.supportsHDR {
                    topBadgeButton(
                        title: state.hdrMode == .auto ? "HDR A" : "HDR",
                        active: state.hdrMode.isActive,
                        crossed: state.hdrMode == .off
                    ) {
                        state.cycleHDR()
                    }
                } else {
                    topBadgeButton(
                        title: state.mode.isVideoMode ? "EIS" : state.mode.rawValue.uppercased(),
                        active: state.mode.isVideoMode,
                        crossed: false
                    ) {
                        if state.mode.isVideoMode {
                            state.showTransientBanner("Video Stabilization Active")
                        }
                    }
                }

                Spacer(minLength: 4)

                // 3. AI Scene Toggle
                topBadgeButton(
                    title: "AI",
                    active: state.aiEnabled,
                    crossed: false
                ) {
                    state.toggleAI()
                }

                Spacer(minLength: 4)

                // 4. Aspect Ratio (Photo) or Resolution/FPS (Video)
                topBadgeButton(
                    title: state.mode.isVideoMode ? state.videoQuality.rawValue : state.aspectRatio.rawValue,
                    active: false,
                    crossed: false
                ) {
                    state.cycleAspectOrVideoQuality()
                }

                Spacer(minLength: 4)

                // 5. Timer
                topTimerButton

                Spacer(minLength: 4)

                // 6. Expandable Drawer / Settings
                topIconButton(
                    systemName: state.isTopDrawerExpanded ? "chevron.up" : "chevron.down",
                    active: state.isTopDrawerExpanded,
                    accessibilityLabel: "More options"
                ) {
                    withAnimation(CamTheme.quickAnimation) {
                        state.isTopDrawerExpanded.toggle()
                    }
                }
            }
            .frame(height: 44)
            .padding(.horizontal, 16)

            if state.isTopDrawerExpanded {
                quickDrawer
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private var topTimerButton: some View {
        Button(action: { state.cycleTimer() }) {
            HStack(spacing: 2) {
                Image(systemName: "timer")
                    .font(.system(size: 16, weight: .medium))
                if state.timerDuration != .off {
                    Text(state.timerDuration.label)
                        .font(.system(size: 11, weight: .bold))
                }
            }
            .foregroundColor(state.timerDuration != .off ? CamTheme.accentYellow : CamTheme.textPrimary)
            .frame(minWidth: 36, minHeight: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var quickDrawer: some View {
        HStack(spacing: 12) {
            drawerChip(
                icon: "grid",
                title: "Grid",
                active: state.gridEnabled
            ) {
                state.toggleGrid()
            }

            if state.capabilities.supportsMacroLens && state.position == .rear {
                drawerChip(
                    icon: "camera.macro",
                    title: "Macro",
                    active: state.lens == .macro
                ) {
                    state.toggleMacroLens()
                }
            }

            if state.mode.supportsProControls && state.capabilities.supportsRaw10 {
                drawerChip(
                    icon: "doc.plaintext",
                    title: "RAW10",
                    active: state.proParams.rawCaptureEnabled
                ) {
                    state.toggleRawCapture()
                }
            }

            drawerChip(
                icon: "gearshape.fill",
                title: "Settings",
                active: false
            ) {
                state.isTopDrawerExpanded = false
                state.showSettingsSheet = true
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(CamTheme.panelScrim)
    }

    private func topIconButton(
        systemName: String,
        active: Bool,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(active ? CamTheme.accentYellow : CamTheme.textPrimary)
                .frame(width: 36, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }

    private func topBadgeButton(
        title: String,
        active: Bool,
        crossed: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundColor(active ? CamTheme.accentYellow : (crossed ? CamTheme.textMuted : CamTheme.textPrimary))
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .stroke(
                            active ? CamTheme.accentYellow : CamTheme.hairline,
                            lineWidth: 1
                        )
                )
                .frame(minHeight: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func drawerChip(
        icon: String,
        title: String,
        active: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
            }
            .foregroundColor(active ? CamTheme.accentYellow : CamTheme.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(active ? CamTheme.pillHighlight : Color.clear)
            .cornerRadius(8)
        }
        .buttonStyle(.plain)
    }
}
