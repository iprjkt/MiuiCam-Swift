import CoreGraphics
import Foundation
import SwiftUI
import UIKit

/// Single source of truth for MiuiCam-Swift UI (`code.json` HyperOS Camera v1.1.0) & backend orchestration.
@MainActor
public final class CameraState: ObservableObject {
    // MARK: - Mode, Lens & Zoom State
    @Published public var mode: CameraMode = .photo
    @Published public var position: CameraPosition = .rear
    @Published public var lens: CameraLensOption = .wide
    @Published public var zoomFactor: CGFloat = 1.0
    @Published public var zoomExpanded: Bool = false
    @Published public var activeOverlay: CameraOverlayKind = .none
    @Published public var showExposureSlider: Bool = false
    @Published public var showFilterTray: Bool = false
    @Published public var selectedFilterName: String = "Original"
    @Published public var isSessionActive: Bool = false

    // MARK: - HyperOS Transition & Visual Config State
    /// Heavy viewfinder blur mask active during mode / aspect / lens transitions (eliminates black flash).
    @Published public var isSwitchingMode: Bool = false
    /// Toggles `.ultraThinMaterial`/`.thinMaterial` frosted blur vs flat `rgba` fallback.
    @Published public var enableLiveBlur: Bool = DesignTokens.Effects.defaultEnableLiveBlur

    // MARK: - Top Bar & Quick Settings
    @Published public var flashMode: CameraFlashMode = .off
    @Published public var hdrMode: CameraHDRMode = .auto
    @Published public var aiEnabled: Bool = false
    @Published public var aspectRatio: CameraAspectRatio = .fourByThree
    @Published public var videoQuality: VideoQualityPreset = .fhd1080p30
    @Published public var timerDuration: CameraTimerDuration = .off
    @Published public var timedBurstEnabled: Bool = false
    @Published public var tiltShiftEnabled: Bool = false
    @Published public var watermarkEnabled: Bool = false
    @Published public var liveMomentsEnabled: Bool = false
    @Published public var gridEnabled: Bool = false

    public var isTopDrawerExpanded: Bool {
        get { activeOverlay == .quickSettings }
        set { activeOverlay = newValue ? .quickSettings : .none }
    }

    // MARK: - Pro Mode Controls
    @Published public var proParams: ProCameraParameters = ProCameraParameters()
    @Published public var selectedProControl: ProControlField? = nil

    // MARK: - Viewfinder & Capture Feedback
    @Published public var focusPoint: CGPoint? = nil
    @Published public var focusExposureOffset: Double = 0.0
    @Published public var isCapturing: Bool = false
    @Published public var showShutterFlash: Bool = false
    @Published public var countdownRemaining: Int = 0
    @Published public var isRecording: Bool = false
    @Published public var isRecordingPaused: Bool = false
    @Published public var recordingElapsedSeconds: Int = 0
    @Published public var statusBanner: String? = nil

    // MARK: - Media & Sheets
    @Published public var capturedItems: [CapturedMediaItem] = []
    @Published public var showGallerySheet: Bool = false
    @Published public var showSettingsSheet: Bool = false

    // MARK: - Backend
    public let backend: CameraBackendProtocol
    @Published public private(set) var capabilities: CameraBackendCapabilities

    private var recordingTimer: Timer?
    private var focusDismissWorkItem: DispatchWorkItem?
    private var bannerDismissWorkItem: DispatchWorkItem?
    private var zoomCollapseWorkItem: DispatchWorkItem?
    private var blurRevealWorkItem: DispatchWorkItem?
    private var countdownTask: Task<Void, Never>?

    public init(backend: CameraBackendProtocol) {
        self.backend = backend
        self.capabilities = backend.capabilities
    }

    public var latestCapture: CapturedMediaItem? { capturedItems.first }

    /// Whether the active aspect ratio extends edge-to-edge behind BottomControls (`9:16` / `Full`).
    public var usesTranslucentBottomChrome: Bool {
        aspectRatio == .sixteenByNine || aspectRatio == .full
    }

    /// Presets matching real tanzanite HyperOS screenshot (`1×`, `2`, `3` for Photo & Video).
    public var activeZoomPresets: [CGFloat] {
        if position == .front || lens == .macro {
            return [1.0]
        }
        return [1.0, 2.0, 3.0]
    }

    /// Tanzanite S5KHM6 main camera supports up to 20x zoom in Photo modes, 6x in Video.
    public var maxAllowedZoom: CGFloat {
        if position == .front || lens == .macro { return 2.0 }
        switch mode {
        case .video, .slowMotion, .timeLapse, .dualVideo:
            return min(capabilities.maxZoom, 6.0)
        case .ultraHD, .panorama:
            return 1.0
        default:
            return capabilities.maxZoom // 20.0x on S5KHM6
        }
    }

    /// Major arc dial tick marks for `ZoomArcDial`.
    public var zoomArcMajorMarks: [CGFloat] {
        if mode.isVideoMode {
            return [1, 2, 3, 4, 5, 6]
        }
        if maxAllowedZoom >= 20.0 {
            return [1, 2, 4, 6, 10, 15, 20]
        }
        return [1, 2, 4, 5, 6, 10]
    }

    /// Modes shown in the horizontal carousel (primary 5 + active more-sheet mode if selected).
    public var visibleCarouselModes: [CameraMode] {
        if CameraMode.carouselModes.contains(mode) {
            return CameraMode.carouselModes
        }
        var items = CameraMode.carouselModes
        items.append(mode)
        return items
    }

    // MARK: - Lifecycle

    public func onAppear() {
        syncBackendConfiguration()
        isSessionActive = true
        Task {
            await backend.startSession()
        }
    }

    public func onDisappear() {
        cancelCountdown()
        stopRecordingTimer()
        cancelZoomAutoCollapse()
        blurRevealWorkItem?.cancel()
        isSessionActive = false
        backend.stopSession()
    }

    // MARK: - HyperOS Viewfinder Blur Mask Transition (No Black Flash)

    public func triggerModeBlurTransition(holdDuration: TimeInterval = 0.35) {
        blurRevealWorkItem?.cancel()
        isSwitchingMode = true
        let item = DispatchWorkItem { [weak self] in
            withAnimation(DesignTokens.Motion.blurReveal) {
                self?.isSwitchingMode = false
            }
        }
        blurRevealWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + holdDuration, execute: item)
    }

    // MARK: - Overlays & Zoom Dial Auto-Collapse

    public func toggleQuickSettings() {
        hapticLight()
        withAnimation(activeOverlay == .quickSettings ? DesignTokens.Motion.sheetExit : DesignTokens.Motion.sheetEnter) {
            if activeOverlay == .quickSettings {
                activeOverlay = .none
            } else {
                zoomExpanded = false
                showExposureSlider = false
                showFilterTray = false
                activeOverlay = .quickSettings
            }
        }
    }

    public func openMoreModes() {
        guard !isRecording else { return }
        hapticLight()
        withAnimation(DesignTokens.Motion.sheetEnter) {
            zoomExpanded = false
            showExposureSlider = false
            showFilterTray = false
            activeOverlay = .moreModes
        }
    }

    public func dismissOverlay() {
        guard activeOverlay != .none else { return }
        withAnimation(DesignTokens.Motion.sheetExit) {
            activeOverlay = .none
        }
    }

    public func setZoomExpanded(_ expanded: Bool) {
        cancelZoomAutoCollapse()
        withAnimation(DesignTokens.Motion.controlToggle) {
            zoomExpanded = expanded
            if expanded {
                showExposureSlider = false
                showFilterTray = false
                activeOverlay = .none
            }
        }
    }

    public func scheduleZoomAutoCollapse(delay: TimeInterval = 1.0) {
        cancelZoomAutoCollapse()
        let item = DispatchWorkItem { [weak self] in
            withAnimation(DesignTokens.Motion.controlToggle) {
                self?.zoomExpanded = false
            }
        }
        zoomCollapseWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    public func cancelZoomAutoCollapse() {
        zoomCollapseWorkItem?.cancel()
        zoomCollapseWorkItem = nil
    }

    // MARK: - Mode & Lens Actions

    public func selectMode(_ newMode: CameraMode) {
        guard !isRecording else { return }
        let changed = (newMode != mode)
        if changed {
            hapticSelection()
            triggerModeBlurTransition(holdDuration: 0.35)
            withAnimation(DesignTokens.Motion.aspectRatioMorph) {
                mode = newMode
                aspectRatio = newMode.defaultAspectRatio
                showExposureSlider = false
                showFilterTray = false
                if !newMode.supportsProControls {
                    selectedProControl = nil
                }
                if newMode.isVideoMode && flashMode != .torch {
                    flashMode = .off
                }
            }
            if zoomFactor > maxAllowedZoom {
                setZoom(1.0)
            }
            syncBackendConfiguration()
        }
        if activeOverlay == .moreModes {
            dismissOverlay()
        }
    }

    public func stepMode(delta: Int) {
        let items = visibleCarouselModes
        guard let idx = items.firstIndex(of: mode) else { return }
        let next = idx + delta
        guard items.indices.contains(next) else { return }
        selectMode(items[next])
    }

    public func toggleCameraPosition() {
        guard !isRecording else { return }
        hapticLight()
        triggerModeBlurTransition(holdDuration: 0.42)
        position = (position == .rear) ? .front : .rear
        if position == .front {
            lens = .wide
            setZoom(1.0)
        }
        syncBackendConfiguration()
        showTransientBanner(position == .front ? "Front 20MP" : lens.displayName)
    }

    public func toggleMacroLens() {
        guard capabilities.supportsMacroLens, position == .rear, !isRecording else { return }
        hapticSelection()
        triggerModeBlurTransition(holdDuration: 0.40)
        lens = (lens == .macro) ? .wide : .macro
        setZoom(1.0)
        syncBackendConfiguration()
        showTransientBanner(lens == .macro ? "Macro (SC202V)" : "Wide 108MP (S5KHM6)")
    }

    public func setZoom(_ factor: CGFloat) {
        let clamped = min(max(factor, capabilities.minZoom), maxAllowedZoom)
        guard abs(clamped - zoomFactor) > 0.005 else { return }
        zoomFactor = clamped
        backend.setZoom(clamped)
    }

    // MARK: - Top Bar & Quick Settings Actions

    public func cycleFlash() {
        hapticLight()
        flashMode = flashMode.next(forVideo: mode.isVideoMode)
        backend.setFlashMode(flashMode)
        showTransientBanner("Flash: \(flashMode.label)")
    }

    public func cycleHDR() {
        hapticLight()
        hdrMode = hdrMode.next
        backend.setHDRMode(hdrMode)
        showTransientBanner("HDR \(hdrMode.rawValue)")
    }

    public func toggleAI() {
        hapticLight()
        aiEnabled.toggle()
        showTransientBanner(aiEnabled ? "AI Camera On" : "AI Camera Off")
    }

    public func cycleAspectOrVideoQuality() {
        hapticLight()
        if mode.isVideoMode {
            videoQuality = videoQuality.next
            syncBackendConfiguration()
            showTransientBanner("Video \(videoQuality.rawValue)")
        } else {
            cycleAspectRatio()
        }
    }

    public func cycleAspectRatio() {
        hapticLight()
        triggerModeBlurTransition(holdDuration: 0.35)
        withAnimation(DesignTokens.Motion.aspectRatioMorph) {
            aspectRatio = aspectRatio.next
        }
        syncBackendConfiguration()
        showTransientBanner("Aspect \(aspectRatio.rawValue)")
    }

    public func cycleTimer() {
        hapticLight()
        timerDuration = timerDuration.next
        showTransientBanner("Timer: \(timerDuration.label)")
    }

    public func toggleTimedBurst() {
        hapticLight()
        timedBurstEnabled.toggle()
        showTransientBanner(timedBurstEnabled ? "Timed Burst On" : "Timed Burst Off")
    }

    public func toggleTiltShift() {
        hapticLight()
        tiltShiftEnabled.toggle()
        showTransientBanner(tiltShiftEnabled ? "Tilt-Shift On" : "Tilt-Shift Off")
    }

    public func toggleWatermark() {
        hapticLight()
        watermarkEnabled.toggle()
        showTransientBanner(watermarkEnabled ? "Watermark On" : "Watermark Off")
    }

    public func toggleLiveMoments() {
        hapticLight()
        liveMomentsEnabled.toggle()
        showTransientBanner(liveMomentsEnabled ? "Live Moments On" : "Live Moments Off")
    }

    public func toggleGrid() {
        hapticLight()
        gridEnabled.toggle()
    }

    public func toggleRawCapture() {
        guard capabilities.supportsRaw10 else { return }
        hapticLight()
        proParams.rawCaptureEnabled.toggle()
        backend.setProParameters(proParams)
        showTransientBanner(proParams.rawCaptureEnabled ? "RAW10 Enabled" : "RAW10 Off")
    }

    // MARK: - Pro & Exposure Parameter Updates

    public func updateProParameters(_ mutate: (inout ProCameraParameters) -> Void) {
        mutate(&proParams)
        backend.setProParameters(proParams)
    }

    public func resetSelectedProControl() {
        guard let field = selectedProControl else { return }
        hapticLight()
        updateProParameters { p in
            switch field {
            case .whiteBalance: p.whiteBalanceKelvin = nil
            case .focus: p.focusPosition = nil
            case .shutter: p.shutterSeconds = nil
            case .iso: p.iso = nil
            case .exposureBias: p.exposureBiasEV = 0.0
            }
        }
    }

    // MARK: - Viewfinder Focus

    public func handleTapToFocus(normalizedPoint: CGPoint) {
        if activeOverlay != .none {
            dismissOverlay()
            return
        }
        if showFilterTray || showExposureSlider {
            withAnimation(DesignTokens.Motion.controlToggle) {
                showFilterTray = false
                showExposureSlider = false
            }
            return
        }
        hapticLight()
        focusPoint = normalizedPoint
        focusExposureOffset = proParams.exposureBiasEV
        backend.focus(at: normalizedPoint)
        scheduleFocusReticleDismiss()
    }

    public func adjustFocusExposure(deltaEV: Double) {
        let clamped = min(max(focusExposureOffset + deltaEV, -4.0), 4.0)
        focusExposureOffset = clamped
        updateProParameters { $0.exposureBiasEV = clamped }
        scheduleFocusReticleDismiss()
    }

    private func scheduleFocusReticleDismiss() {
        focusDismissWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.focusPoint = nil
        }
        focusDismissWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: item)
    }

    // MARK: - Shutter / Capture / Video Recording

    public func handleShutterPressed() {
        if countdownRemaining > 0 {
            cancelCountdown()
            return
        }
        if mode.isVideoMode {
            if isRecording {
                stopVideoCapture()
            } else {
                startVideoCapture()
            }
            return
        }
        if timerDuration != .off {
            startCountdownCapture(seconds: timerDuration.rawValue)
        } else {
            performStillCapture()
        }
    }

    public func toggleRecordingPause() {
        guard isRecording else { return }
        hapticLight()
        isRecordingPaused.toggle()
        backend.setVideoRecordingPaused(isRecordingPaused)
        showTransientBanner(isRecordingPaused ? "Recording Paused" : "Recording Resumed")
    }

    public func captureVideoSnapshot() {
        guard isRecording else { return }
        performStillCapture()
    }

    private func startCountdownCapture(seconds: Int) {
        cancelCountdown()
        countdownRemaining = seconds
        countdownTask = Task { [weak self] in
            guard let self else { return }
            var remaining = seconds
            while remaining > 0 {
                if Task.isCancelled { return }
                self.countdownRemaining = remaining
                self.hapticLight()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                remaining -= 1
            }
            if !Task.isCancelled {
                self.countdownRemaining = 0
                self.performStillCapture()
            }
        }
    }

    private func cancelCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
        countdownRemaining = 0
    }

    private func performStillCapture() {
        guard !isCapturing else { return }
        isCapturing = true
        hapticMedium()

        withAnimation(.easeOut(duration: 0.08)) {
            showShutterFlash = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) { [weak self] in
            withAnimation(.easeOut(duration: 0.14)) {
                self?.showShutterFlash = false
            }
        }

        let activeMode = mode
        let activeRatio = aspectRatio
        let activePro = proParams
        Task { [weak self] in
            guard let self else { return }
            let item = await self.backend.capturePhoto(
                mode: activeMode,
                aspectRatio: activeRatio,
                pro: activePro
            )
            if let item {
                self.capturedItems.insert(item, at: 0)
                if self.capturedItems.count > 24 {
                    self.capturedItems.removeLast(self.capturedItems.count - 24)
                }
            }
            self.isCapturing = false
        }
    }

    private func startVideoCapture() {
        hapticMedium()
        withAnimation(DesignTokens.Motion.controlToggle) {
            activeOverlay = .none
            showExposureSlider = false
            showFilterTray = false
            isRecording = true
            isRecordingPaused = false
        }
        recordingElapsedSeconds = 0
        backend.startVideoRecording(quality: videoQuality)
        recordingTimer?.invalidate()
        recordingTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isRecording, !self.isRecordingPaused else { return }
                self.recordingElapsedSeconds += 1
            }
        }
    }

    private func stopVideoCapture() {
        hapticMedium()
        let durationText = formattedRecordingTime
        isRecording = false
        isRecordingPaused = false
        stopRecordingTimer()
        showTransientBanner("Saving video...")
        Task { [weak self] in
            guard let self else { return }
            if let item = await self.backend.stopVideoRecording() {
                self.capturedItems.insert(item, at: 0)
                if self.capturedItems.count > 24 {
                    self.capturedItems.removeLast(self.capturedItems.count - 24)
                }
                self.showTransientBanner("Saved Video (\(durationText))")
            } else {
                self.showTransientBanner("Video save failed")
            }
        }
    }

    private func stopRecordingTimer() {
        recordingTimer?.invalidate()
        recordingTimer = nil
    }

    public var formattedRecordingTime: String {
        let mins = recordingElapsedSeconds / 60
        let secs = recordingElapsedSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    // MARK: - Helpers

    private func syncBackendConfiguration() {
        backend.configure(
            mode: mode,
            position: position,
            lens: lens,
            aspectRatio: aspectRatio,
            videoQuality: videoQuality
        )
        backend.setFlashMode(flashMode)
        backend.setHDRMode(hdrMode)
        backend.setProParameters(proParams)
        backend.setZoom(zoomFactor)
    }

    public func showTransientBanner(_ text: String) {
        bannerDismissWorkItem?.cancel()
        withAnimation(.easeOut(duration: 0.16)) {
            statusBanner = text
        }
        let item = DispatchWorkItem { [weak self] in
            withAnimation(.easeOut(duration: 0.20)) {
                self?.statusBanner = nil
            }
        }
        bannerDismissWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: item)
    }

    public func hapticLight() {
        let gen = UIImpactFeedbackGenerator(style: .light)
        gen.impactOccurred()
    }

    private func hapticMedium() {
        let gen = UIImpactFeedbackGenerator(style: .medium)
        gen.impactOccurred()
    }

    private func hapticSelection() {
        let gen = UISelectionFeedbackGenerator()
        gen.selectionChanged()
    }
}

/// Interactive parameter slots shown in `ProControlsBar`.
public enum ProControlField: String, CaseIterable, Identifiable {
    case whiteBalance = "WB"
    case focus = "F"
    case shutter = "S"
    case iso = "ISO"
    case exposureBias = "EV"

    public var id: String { rawValue }
    public var title: String { rawValue }

    public func formattedValue(for params: ProCameraParameters) -> String {
        switch self {
        case .whiteBalance:
            if let k = params.whiteBalanceKelvin { return "\(k)K" }
            return "Auto"
        case .focus:
            if let f = params.focusPosition { return String(format: "%.2f", f) }
            return "Auto"
        case .shutter:
            return ProCameraParameters.formatShutter(params.shutterSeconds)
        case .iso:
            if let iso = params.iso { return "\(iso)" }
            return "Auto"
        case .exposureBias:
            if abs(params.exposureBiasEV) < 0.05 { return "0.0" }
            return String(format: "%+.1f", params.exposureBiasEV)
        }
    }

    public func isManual(for params: ProCameraParameters) -> Bool {
        switch self {
        case .whiteBalance: return params.whiteBalanceKelvin != nil
        case .focus: return params.focusPosition != nil
        case .shutter: return params.shutterSeconds != nil
        case .iso: return params.iso != nil
        case .exposureBias: return abs(params.exposureBiasEV) >= 0.05
        }
    }
}
