import AVFoundation
import CoreGraphics
import CoreMedia
import Darwin
import Foundation
import ImageIO
import Photos
import SwiftUI
import UIKit

/// Wire contract between `MiuiCam-Swift` and optional `mtkcamd` userspace ISP daemon.
/// When `/dev/mtkcam0` is present directly (HakiOS MT6789 M3 kernel driver), `MtkCameraHALBridge`
/// streams live MTK-LSB-10 RAW10 frames directly from `/dev/mtkcam0` using `kern.hakios.cam_*`
/// sysctls and an integer fixed-point half-res Bayer demosaic + CCM + AE + AWB + CDAF pipeline.
public struct MtkCamControlPayload: Codable, Equatable {
    public let command: String
    public let sensorSlot: Int
    public let zoom: Double
    public let flashMode: String
    public let iso: Int?
    public let shutterMicroseconds: Int?
    public let exposureBiasEV: Double
    public let whiteBalanceKelvin: Int?
    public let focusDacPosition: Int?
    public let raw10: Bool
}

@MainActor
final class MtkPreviewSurfaceModel: ObservableObject {
    @Published var currentFrame: CGImage? = nil
    @Published var daemonConnected: Bool = false
    @Published var activeSensorName: String = "S5KHM6 (cam0)"
    @Published var zoomScale: CGFloat = 1.0
    @Published var statusLine: String = "Initializing MT6789 ISP..."
}

/// Direct kernel `/dev/mtkcam0` streaming + fixed-point Bayer RAW10 ISP bridge for HakiOS (MT6789).
@MainActor
public final class MtkCameraHALBridge: CameraBackendProtocol {
    public static let deviceNodePath = "/dev/mtkcam0"
    public static let torchNodePath = "/dev/hakios-torch"
    public static let daemonSocketPath = "/private/var/run/mtkcamd.sock"

    public let capabilities = CameraBackendCapabilities(
        kind: .mtkHAL,
        zoomPresets: [1.0, 2.0, 3.0],
        minZoom: 1.0,
        maxZoom: 20.0,
        supportsRaw10: true,
        supportsMacroLens: true,
        sensorDescription: "MT6789 SENINF/CAMSV2 (S5KHM6 20x + OV20B40 + SC202V)",
        diagnosticsEndpoint: "/dev/mtkcam0"
    )

    public var isAvailable: Bool {
        access(Self.deviceNodePath, F_OK) == 0 || access(Self.daemonSocketPath, F_OK) == 0
    }

    private let surfaceModel = MtkPreviewSurfaceModel()
    private let streamQueue = DispatchQueue(label: "com.hakios.miuicamera.mtkstream", qos: .userInteractive)
    private let workerState = StreamWorkerState()
    private let videoRecorder = MtkVideoRecorder()

    private var activeSlot: Int = 0 // 0=cam0 S5KHM6, 1=cam1 OV20B40, 3=cam3 SC202V
    private var activeKernelMode: Int32 = 4 // 4=S5KHM6 1080p, 3=SC202V 1600x1200, 1=OV20B40 720p
    private var isStreaming: Bool = false
    private var lastZoom: CGFloat = 1.0
    private var lastAspectRatio: CameraAspectRatio = .fourByThree
    private var lastFlash: CameraFlashMode = .off
    private var lastPro: ProCameraParameters = ProCameraParameters()
    private var bgObserver: NSObjectProtocol?

    public init() {
        bgObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.stopSession()
            }
        }
    }

    deinit {
        if let obs = bgObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    public var previewView: AnyView {
        AnyView(MtkHALPreviewView(model: surfaceModel))
    }

    public func startSession() async {
        guard isAvailable else {
            surfaceModel.daemonConnected = false
            return
        }
        guard !isStreaming else { return }
        isStreaming = true
        surfaceModel.daemonConnected = true
        surfaceModel.statusLine = "Starting \(surfaceModel.activeSensorName)..."

        let mode = activeKernelMode
        let orient = Self.orientation(forSlot: activeSlot)
        workerState.setRunning(true, mode: mode, orientation: orient)

        streamQueue.async { [weak self] in
            self?.runStreamLoop()
        }
    }

    public func stopSession() {
        guard isStreaming else { return }
        isStreaming = false
        workerState.setRecording(false, paused: false)
        videoRecorder.abortRecording()
        workerState.setRunning(false, mode: 0, orientation: .rearMain90CW)
        Self.writeSysctlInt("kern.hakios.cam_stream", value: 0)
        Self.setTorchLevel(0)
        surfaceModel.daemonConnected = false
        surfaceModel.statusLine = "Camera stopped"
    }

    public func configure(
        mode: CameraMode,
        position: CameraPosition,
        lens: CameraLensOption,
        aspectRatio: CameraAspectRatio,
        videoQuality: VideoQualityPreset
    ) {
        let newSlot: Int
        let newMode: Int32
        let newName: String

        if position == .front {
            newSlot = 1
            newMode = 1 // OV20B40 1280x720 4-lane D-PHY
            newName = "OV20B40 Front 20MP"
        } else if lens == .macro {
            newSlot = 3
            newMode = 3 // SC202V 1600x1200 1-lane D-PHY
            newName = "SC202V Macro 2MP"
        } else {
            newSlot = 0
            newMode = 4 // S5KHM6 1920x1080 3-trio C-PHY
            newName = "S5KHM6 Main 108MP"
        }

        let changed = (newMode != activeKernelMode) || (newSlot != activeSlot)
        activeSlot = newSlot
        activeKernelMode = newMode
        lastAspectRatio = aspectRatio
        surfaceModel.activeSensorName = newName
        workerState.setAspectRatio(aspectRatio)
        workerState.setVideoMode(mode.isVideoMode)
        _ = videoQuality

        if isStreaming && changed {
            surfaceModel.statusLine = "Switching to \(newName)..."
            workerState.setMode(newMode, orientation: Self.orientation(forSlot: newSlot))
        }
    }

    /// Per-lens physical sensor mounting orientation on tanzanite (Redmi Note 14 4G):
    /// - slot 0 (S5KHM6 Main):  90° CW portrait, non-mirrored
    /// - slot 3 (SC202V Macro): mounted 180° relative to main -> 270° CW portrait, non-mirrored
    /// - slot 1 (OV20B40 Front): 270° CW + horizontal mirror (upright selfie)
    private static func orientation(forSlot slot: Int) -> LensSensorOrientation {
        switch slot {
        case 1: return .frontMirrored
        case 3: return .rearMacro180
        default: return .rearMain90CW
        }
    }

    public func setZoom(_ factor: CGFloat) {
        lastZoom = max(1.0, min(20.0, factor))
        surfaceModel.zoomScale = lastZoom
        workerState.setZoom(lastZoom)
    }

    public func setFlashMode(_ mode: CameraFlashMode) {
        lastFlash = mode
        if mode == .torch {
            Self.setTorchLevel(100)
        } else {
            Self.setTorchLevel(0)
        }
    }

    public func setHDRMode(_ mode: CameraHDRMode) {
        _ = mode
    }

    public func setProParameters(_ params: ProCameraParameters) {
        lastPro = params
        workerState.setPro(params)
    }

    public func focus(at normalizedPoint: CGPoint) {
        workerState.triggerFocus(at: normalizedPoint)
    }

    public func capturePhoto(
        mode: CameraMode,
        aspectRatio: CameraAspectRatio,
        pro: ProCameraParameters
    ) async -> CapturedMediaItem? {
        lastPro = pro
        let useFlash = (lastFlash == .on || lastFlash == .auto) && activeSlot != 1
        if useFlash {
            Self.setTorchLevel(160)
            try? await Task.sleep(nanoseconds: 120_000_000)
        }
        defer {
            if useFlash && lastFlash != .torch {
                Self.setTorchLevel(0)
            }
        }

        guard let frame = surfaceModel.currentFrame else { return nil }
        let finalImg = Self.applyZoomCrop(frame, zoom: lastZoom, aspect: aspectRatio) ?? frame
        let sensorName = surfaceModel.activeSensorName
        let saved = await Task.detached(priority: .userInitiated) {
            Self.saveJPEGAndImportToPhotos(finalImg)
        }.value

        let photosNote = saved.savedToPhotos ? " • Photos" : ""
        return CapturedMediaItem(
            mode: mode,
            fileURL: saved.url,
            summary: "\(sensorName) • \(mode.rawValue)\(photosNote)",
            thumbnailImage: finalImg
        )
    }

    public func startVideoRecording(quality: VideoQualityPreset) {
        videoRecorder.beginRecording(aspectRatio: lastAspectRatio, quality: quality, initialZoom: lastZoom)
        workerState.setRecording(true, paused: false)
    }

    public func setVideoRecordingPaused(_ paused: Bool) {
        workerState.setRecordingPaused(paused)
        videoRecorder.setPaused(paused)
    }

    public func stopVideoRecording() async -> CapturedMediaItem? {
        workerState.setRecording(false, paused: false)
        let fallbackFrame = surfaceModel.currentFrame
        let sensorName = surfaceModel.activeSensorName
        let zoom = lastZoom
        let aspect = lastAspectRatio

        guard let result = await videoRecorder.finishRecording(
            fallbackFrame: fallbackFrame,
            zoom: zoom,
            aspect: aspect
        ) else {
            return nil
        }

        let imported = await Task.detached(priority: .userInitiated) {
            Self.importVideoToPhotos(url: result.url)
        }.value

        let photosNote = imported ? " • Photos" : " • Local"
        return CapturedMediaItem(
            mode: .video,
            fileURL: result.url,
            summary: "\(sensorName) • \(result.codecLabel) • \(result.frameCount)f\(photosNote)",
            thumbnailImage: result.thumbnail ?? fallbackFrame
        )
    }

    // MARK: - Background Direct /dev/mtkcam0 Stream Loop

    nonisolated private func runStreamLoop() {
        var currentMode: Int32 = 0
        var lastSeq: UInt64 = 0
        var rawBuf = [UInt8](repeating: 0, count: 120 + 4_000_000)
        var rgbaBuf = [UInt8]()
        let isp = FastBayerISP()
        let af = ContrastAFController()
        var framesInMode: Int = 0
        var lastAfTriggerGen: UInt64 = 0
        var lastManualFocusDac: Int32 = -1
        var fd: Int32 = -1

        defer {
            if fd >= 0 { close(fd) }
            Self.writeSysctlInt("kern.hakios.cam_stream", value: 0)
        }

        while true {
            let snap = workerState.snapshot()
            if !snap.running {
                break
            }

            if snap.mode != currentMode {
                currentMode = snap.mode
                lastSeq = 0
                framesInMode = 0
                lastManualFocusDac = -1
                isp.reset()
                af.reset()
                let initExp: Int32 = (currentMode == 4) ? 2600 : 800
                Self.writeSysctlInt("kern.hakios.cam_gain", value: 4)
                Self.writeSysctlInt("kern.hakios.cam_exposure", value: initExp)
                let rc = Self.writeSysctlInt("kern.hakios.cam_stream", value: currentMode)
                if rc != 0 {
                    // Fallback to SC202V macro if primary sensor mode fails
                    if currentMode != 3 {
                        currentMode = 3
                        _ = Self.writeSysctlInt("kern.hakios.cam_stream", value: 3)
                    }
                }
                usleep(180_000)
            }

            if fd < 0 {
                fd = open(Self.deviceNodePath, O_RDONLY)
                if fd < 0 {
                    usleep(50_000)
                    continue
                }
            }

            // Read 120-byte struct hakios_camera_frame header first to check sequence cheaply
            let hdrRead = rawBuf.withUnsafeMutableBytes { ptr -> Int in
                guard let base = ptr.baseAddress else { return -1 }
                return pread(fd, base, 120, 0)
            }
            if hdrRead < 56 {
                usleep(15_000)
                continue
            }

            let probeHdr = MtkRawFrameHeader.parse(from: rawBuf)
            guard probeHdr.isValid, probeHdr.width >= 64, probeHdr.height >= 64, probeHdr.stride >= probeHdr.width else {
                usleep(15_000)
                continue
            }
            if probeHdr.sequence == lastSeq {
                usleep(2_000)
                continue
            }

            let frameBytes = Int(probeHdr.stride) * Int(probeHdr.height)
            let totalBytes = Int(probeHdr.headerBytes) + frameBytes
            if rawBuf.count < totalBytes {
                rawBuf = [UInt8](repeating: 0, count: totalBytes)
            }

            // Single full pread pins the completed slot in the 4-slot kernel ring buffer (anti-tearing)
            let got = rawBuf.withUnsafeMutableBytes { ptr -> Int in
                guard let base = ptr.baseAddress else { return -1 }
                return pread(fd, base, totalBytes, 0)
            }
            if got < totalBytes {
                usleep(10_000)
                continue
            }

            // Re-parse header from the atomically pinned frame we actually read
            let hdr = MtkRawFrameHeader.parse(from: rawBuf)
            guard hdr.isValid, hdr.width >= 64, hdr.height >= 64, hdr.stride >= hdr.width else {
                usleep(10_000)
                continue
            }

            lastSeq = hdr.sequence
            framesInMode += 1

            let res = isp.demosaicPortrait(
                raw: rawBuf,
                headerBytes: Int(hdr.headerBytes),
                width: Int(hdr.width),
                height: Int(hdr.height),
                stride: Int(hdr.stride),
                bayer: Int(hdr.bayer),
                orientation: snap.orientation,
                evBias: snap.evBias,
                manualWBKelvin: snap.manualWBKelvin,
                focusROI: snap.focusPoint,
                rgbaOut: &rgbaBuf
            )

            // VCM Contrast-Detection Autofocus (CDAF) + Pro manual focus on S5KHM6 (mode 4)
            let supportsVcmAF = (currentMode == 4)
            if supportsVcmAF {
                if let manualFocus = snap.manualFocusPosition {
                    // Pro manual focus: 0.0 = macro (near, ~920 DAC) .. 1.0 = infinity (far, ~120 DAC)
                    let clamped = max(0.0, min(1.0, manualFocus))
                    let dac = Int32(((1.0 - clamped) * 800.0 + 120.0).rounded())
                    if dac != lastManualFocusDac {
                        lastManualFocusDac = dac
                        af.setManual(dac: dac)
                        Self.writeSysctlInt("kern.hakios.cam_focus", value: dac)
                    }
                } else {
                    lastManualFocusDac = -1
                    if snap.afTriggerGen != lastAfTriggerGen {
                        lastAfTriggerGen = snap.afTriggerGen
                        af.triggerSweep()
                    } else if framesInMode == 6 {
                        // Initial autofocus once startup AE settles
                        af.triggerSweep()
                    }
                    if let nextDac = af.step(sharpness: res.roiSharpness, roiLuma: res.roiLuma) {
                        Self.writeSysctlInt("kern.hakios.cam_focus", value: nextDac)
                    }
                }
            }

            // Apply smooth closed-loop AE or Pro manual ISO/shutter (paused during active AF sweep)
            if framesInMode % 4 == 1 && !af.isSweeping {
                if let manualISO = snap.manualISO {
                    let g = max(0, min(15, (manualISO / 100) - 1))
                    Self.writeSysctlInt("kern.hakios.cam_gain", value: Int32(g))
                } else if let manualExpUs = snap.manualShutterUs {
                    let lines = max(16, min(6200, manualExpUs / 16))
                    Self.writeSysctlInt("kern.hakios.cam_exposure", value: Int32(lines))
                } else {
                    isp.stepAutoExposure(
                        meanLuma: res.meanLuma,
                        evBias: snap.evBias,
                        mode: currentMode,
                        preferFastShutter: snap.isVideoMode || snap.isRecording
                    )
                }
            }

            if let cg = Self.makeCGImage(rgba: rgbaBuf, width: res.outWidth, height: res.outHeight) {
                if snap.isRecording && !snap.isRecordingPaused {
                    videoRecorder.enqueueFrame(cg: cg, zoom: snap.zoom, aspect: snap.aspectRatio)
                }
                let afTag = supportsVcmAF ? " • \(af.statusLabel)" : ""
                let fpsStr = "\(hdr.width)×\(hdr.height) RAW10 • #\(hdr.sequence)\(afTag)"
                Task { @MainActor [weak self] in
                    guard let self, self.isStreaming else { return }
                    self.surfaceModel.currentFrame = cg
                    self.surfaceModel.statusLine = fpsStr
                }
            }
        }
    }

    // MARK: - Helpers (sysctl, torch, CGImage, JPEG + iOS Photos save)

    @discardableResult
    nonisolated private static func writeSysctlInt(_ name: String, value: Int32) -> Int32 {
        var v = value
        return name.withCString { cname in
            sysctlbyname(cname, nil, nil, &v, MemoryLayout<Int32>.size)
        }
    }

    nonisolated private static func setTorchLevel(_ level: Int) {
        let fd = open(Self.torchNodePath, O_WRONLY)
        guard fd >= 0 else { return }
        defer { close(fd) }
        let s = "\(max(0, min(200, level)))\n"
        _ = s.withCString { write(fd, $0, strlen($0)) }
    }

    nonisolated private static func makeCGImage(rgba: [UInt8], width: Int, height: Int) -> CGImage? {
        guard width > 0, height > 0, rgba.count >= width * height * 4 else { return nil }
        let data = Data(rgba.prefix(width * height * 4)) as CFData
        guard let provider = CGDataProvider(data: data) else { return nil }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    private static func applyZoomCrop(_ img: CGImage, zoom: CGFloat, aspect: CameraAspectRatio) -> CGImage? {
        let w = CGFloat(img.width)
        let h = CGFloat(img.height)
        let z = max(1.0, zoom)
        var cw = w / z
        var ch = h / z
        if let ratio = aspect.portraitHeightToWidth {
            if ch / cw > ratio {
                ch = cw * ratio
            } else {
                cw = ch / ratio
            }
        }
        let rect = CGRect(x: (w - cw) * 0.5, y: (h - ch) * 0.5, width: cw, height: ch).integral
        return img.cropping(to: rect)
    }

    nonisolated private static func saveJPEGAndImportToPhotos(_ img: CGImage) -> (url: URL, savedToPhotos: Bool) {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("MiuiCam", isDirectory: true)
            ?? URL(fileURLWithPath: "/private/var/tmp/MiuiCam", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let ms = Int64((Date().timeIntervalSince1970 * 1000.0).rounded())
        let filename = "IMG_\(ms).jpg"
        let url = dir.appendingPathComponent(filename)
        guard let jpegData = UIImage(cgImage: img).jpegData(compressionQuality: 0.94) else {
            return (url, false)
        }
        try? jpegData.write(to: url, options: .atomic)

        // Persist directly to iOS Photos library (assetsd via PhotoKit)
        var savedToPhotos = false
        let opts = PHAssetResourceCreationOptions()
        opts.originalFilename = filename
        do {
            try PHPhotoLibrary.shared().performChangesAndWait {
                let req = PHAssetCreationRequest.forAsset()
                req.addResource(with: .photo, data: jpegData, options: opts)
            }
            savedToPhotos = true
        } catch {
            // Fallback to UIKit legacy photo album writer if PhotoKit returns an error
            if let uiImg = UIImage(data: jpegData) {
                DispatchQueue.main.async {
                    UIImageWriteToSavedPhotosAlbum(uiImg, nil, nil, nil)
                }
            }
        }
        return (url, savedToPhotos)
    }

    nonisolated private static func importVideoToPhotos(url: URL) -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        let opts = PHAssetResourceCreationOptions()
        opts.originalFilename = url.lastPathComponent
        opts.shouldMoveFile = false
        do {
            try PHPhotoLibrary.shared().performChangesAndWait {
                let req = PHAssetCreationRequest.forAsset()
                req.addResource(with: .video, fileURL: url, options: opts)
            }
            Self.appendVideoDebugLog("Photos import OK: \(url.lastPathComponent)")
            return true
        } catch {
            Self.appendVideoDebugLog("PHPhotoLibrary video import error: \(error.localizedDescription)")
            if UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(url.path) {
                DispatchQueue.main.async {
                    UISaveVideoAtPathToSavedPhotosAlbum(url.path, nil, nil, nil)
                }
                Self.appendVideoDebugLog("Fallback UISaveVideoAtPathToSavedPhotosAlbum dispatched")
                return true
            }
            Self.appendVideoDebugLog("UIVideoAtPathIsCompatibleWithSavedPhotosAlbum returned false for \(url.lastPathComponent)")
            return false
        }
    }

    nonisolated fileprivate static func appendVideoDebugLog(_ message: String) {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("MiuiCam", isDirectory: true)
            ?? URL(fileURLWithPath: "/private/var/tmp/MiuiCam", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let logURL = dir.appendingPathComponent("video_debug.log")
        let line = "[\(Int(Date().timeIntervalSince1970))] \(message)\n"
        if let data = line.data(using: .utf8) {
            if let fh = try? FileHandle(forWritingTo: logURL) {
                _ = try? fh.seekToEnd()
                try? fh.write(contentsOf: data)
                try? fh.close()
            } else {
                try? data.write(to: logURL, options: .atomic)
            }
        }
    }
}

// MARK: - Pure-Swift QuickTime Motion-JPEG (.mov) Video Recorder (Zero VideoToolbox / AppleAVE Dependency)

private final class MtkVideoRecorder: @unchecked Sendable {
    struct FinishResult {
        let url: URL
        let codecLabel: String
        let frameCount: Int
        let thumbnail: CGImage?
    }

    private let videoQueue = DispatchQueue(label: "com.hakios.miuicamera.videowriter", qos: .userInitiated)
    private let lock = NSLock()

    // Protected by `lock`
    private var isActive: Bool = false
    private var isEncodingFrame: Bool = false
    private var isPaused: Bool = false
    private var pauseStartNs: UInt64 = 0
    private var totalPausedNs: UInt64 = 0

    // Accessed exclusively on `videoQueue`
    private var fileHandle: FileHandle?
    private var outputURL: URL?
    private var ftypByteLength: UInt64 = 0
    private var mdatPayloadBytes: UInt64 = 0
    private var writeBuffer = Data()
    private var videoWidth: Int = 0
    private var videoHeight: Int = 0
    private var reusableCtx: CGContext?
    private var jpegQuality: CGFloat = 0.62
    private var frameQuantum: UInt32 = 20
    private var startWallNs: UInt64 = 0
    private var lastFrameWallNs: UInt64 = 0
    private var smoothedZoom: CGFloat = 1.0
    private var logZoomPos: Double = 0.0
    private var logZoomVel: Double = 0.0
    private var frameOffsets: [UInt64] = []
    private var frameSizes: [UInt32] = []
    private var frameTimes600: [UInt32] = []
    private var firstThumbnail: CGImage?

    func beginRecording(aspectRatio: CameraAspectRatio, quality: VideoQualityPreset, initialZoom: CGFloat) {
        let q: CGFloat
        let quantum: UInt32
        switch quality {
        case .hd720p30:
            q = 0.56
            quantum = 20 // 30 FPS grid
        case .fhd1080p30:
            q = 0.62
            quantum = 20 // 30 FPS grid
        case .fhd1080p60:
            q = 0.58     // lighter JPEG so 60p stays fast without dropping frames during zoom
            quantum = 10 // 60 FPS grid
        }
        let z0 = max(1.0, min(20.0, initialZoom))
        _ = aspectRatio

        lock.lock()
        isActive = true
        isEncodingFrame = false
        isPaused = false
        pauseStartNs = 0
        totalPausedNs = 0
        lock.unlock()

        videoQueue.async { [weak self] in
            guard let self else { return }
            self.cleanupFile(deleteFile: true)
            self.jpegQuality = q
            self.frameQuantum = quantum
            self.startWallNs = 0
            self.lastFrameWallNs = 0
            self.smoothedZoom = z0
            self.logZoomPos = log(Double(z0))
            self.logZoomVel = 0.0
            self.writeBuffer.removeAll(keepingCapacity: true)
            self.frameOffsets.removeAll(keepingCapacity: true)
            self.frameSizes.removeAll(keepingCapacity: true)
            self.frameTimes600.removeAll(keepingCapacity: true)
            self.firstThumbnail = nil
            MtkCameraHALBridge.appendVideoDebugLog("beginRecording quality=\(quality.rawValue) q=\(q) z0=\(z0)")
        }
    }

    func setPaused(_ paused: Bool) {
        let nowNs = DispatchTime.now().uptimeNanoseconds
        lock.lock()
        defer { lock.unlock() }
        guard isActive else { return }
        if paused && !isPaused {
            isPaused = true
            pauseStartNs = nowNs
        } else if !paused && isPaused {
            isPaused = false
            if pauseStartNs > 0 && nowNs > pauseStartNs {
                totalPausedNs &+= (nowNs - pauseStartNs)
            }
            pauseStartNs = 0
        }
    }

    func abortRecording() {
        lock.lock()
        isActive = false
        isPaused = false
        lock.unlock()

        videoQueue.async { [weak self] in
            self?.cleanupFile(deleteFile: true)
        }
    }

    /// Non-blocking frame handoff from `/dev/mtkcam0` stream loop; drops frame if JPEG encoder is busy.
    func enqueueFrame(cg: CGImage, zoom: CGFloat, aspect: CameraAspectRatio) {
        lock.lock()
        guard isActive, !isPaused, !isEncodingFrame else {
            lock.unlock()
            return
        }
        isEncodingFrame = true
        let pausedNs = totalPausedNs
        lock.unlock()

        let captureNs = DispatchTime.now().uptimeNanoseconds
        videoQueue.async { [weak self] in
            defer {
                if let self {
                    self.lock.lock()
                    self.isEncodingFrame = false
                    self.lock.unlock()
                }
            }
            guard let self else { return }
            self.lock.lock()
            let stillActive = self.isActive
            self.lock.unlock()
            guard stillActive else { return }

            self.appendFrameOnQueue(cg: cg, zoom: zoom, aspect: aspect, captureNs: captureNs, pausedNs: pausedNs)
        }
    }

    private func deactivateAndReadPausedNs() -> UInt64 {
        lock.lock()
        isActive = false
        let pausedNs = totalPausedNs
        lock.unlock()
        return pausedNs
    }

    func finishRecording(fallbackFrame: CGImage?, zoom: CGFloat, aspect: CameraAspectRatio) async -> FinishResult? {
        let pausedNs = deactivateAndReadPausedNs()

        return await withCheckedContinuation { cont in
            videoQueue.async { [weak self] in
                guard let self else {
                    cont.resume(returning: nil)
                    return
                }

                // Ensure even a very quick tap-record produces at least 2 valid frames
                if self.frameSizes.isEmpty, let fb = fallbackFrame {
                    let t0 = DispatchTime.now().uptimeNanoseconds
                    self.appendFrameOnQueue(cg: fb, zoom: zoom, aspect: aspect, captureNs: t0, pausedNs: pausedNs)
                    self.appendFrameOnQueue(cg: fb, zoom: zoom, aspect: aspect, captureNs: t0 + 100_000_000, pausedNs: pausedNs)
                }

                guard let fh = self.fileHandle,
                      let url = self.outputURL,
                      !self.frameSizes.isEmpty else {
                    MtkCameraHALBridge.appendVideoDebugLog("finishRecording failed: no frames written")
                    self.cleanupFile(deleteFile: true)
                    cont.resume(returning: nil)
                    return
                }

                let frameCount = self.frameSizes.count
                let thumb = self.firstThumbnail

                do {
                    // Flush any buffered JPEG frame data before patching headers
                    if !self.writeBuffer.isEmpty {
                        try fh.write(contentsOf: self.writeBuffer)
                        self.writeBuffer.removeAll(keepingCapacity: true)
                    }

                    // 1. Patch `wide` + `mdat` header (32-bit standard or 64-bit extended if >= 4 GiB)
                    let mdatSize32 = 8 &+ self.mdatPayloadBytes
                    if mdatSize32 < 0xFFFF_FF00 {
                        try fh.seek(toOffset: self.ftypByteLength + 8)
                        var szBE = UInt32(mdatSize32).bigEndian
                        try fh.write(contentsOf: Data(bytes: &szBE, count: 4))
                    } else {
                        try fh.seek(toOffset: self.ftypByteLength)
                        var extHdr = Data()
                        Self.appendBE32(&extHdr, 1)
                        extHdr.append(contentsOf: "mdat".utf8)
                        Self.appendBE64(&extHdr, 16 &+ self.mdatPayloadBytes)
                        try fh.write(contentsOf: extHdr)
                    }

                    // 2. Append QuickTime `moov` atom at end of file
                    let moov = Self.buildMoovAtom(
                        width: self.videoWidth,
                        height: self.videoHeight,
                        offsets: self.frameOffsets,
                        sizes: self.frameSizes,
                        times600: self.frameTimes600,
                        frameQuantum: self.frameQuantum
                    )
                    _ = try fh.seekToEnd()
                    try fh.write(contentsOf: moov)
                    try fh.synchronize()
                    try fh.close()

                    self.fileHandle = nil
                    self.outputURL = nil

                    let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
                    let fileSize = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
                    MtkCameraHALBridge.appendVideoDebugLog(
                        "finishRecording OK: \(url.lastPathComponent) \(self.videoWidth)x\(self.videoHeight) frames=\(frameCount) bytes=\(fileSize)"
                    )

                    if fileSize > 0 {
                        cont.resume(returning: FinishResult(
                            url: url,
                            codecLabel: "MOV",
                            frameCount: frameCount,
                            thumbnail: thumb
                        ))
                    } else {
                        try? FileManager.default.removeItem(at: url)
                        cont.resume(returning: nil)
                    }
                } catch {
                    MtkCameraHALBridge.appendVideoDebugLog("finishRecording I/O error: \(error.localizedDescription)")
                    self.cleanupFile(deleteFile: true)
                    cont.resume(returning: nil)
                }
            }
        }
    }

    // MARK: - Private Pure-Swift QuickTime MJPEG Muxer Helpers (videoQueue only)

    private func appendFrameOnQueue(
        cg: CGImage,
        zoom: CGFloat,
        aspect: CameraAspectRatio,
        captureNs: UInt64,
        pausedNs: UInt64
    ) {
        let clampedTargetZoom = max(1.0, min(20.0, zoom))
        let logTarget = log(Double(clampedTargetZoom))
        if fileHandle == nil {
            let dims = Self.computeOutputSize(from: cg, aspect: aspect)
            guard openOutputFile(width: dims.width, height: dims.height) else { return }
            startWallNs = captureNs
            lastFrameWallNs = captureNs
            smoothedZoom = clampedTargetZoom
            logZoomPos = logTarget
            logZoomVel = 0.0
        } else {
            // Exact analytical critically-damped spring (zeta = 1.0, omega = 12.5 rad/s -> ~0.35s silky ease-in/out)
            let dtSec = (captureNs > lastFrameWallNs)
                ? min(0.10, max(0.004, Double(captureNs - lastFrameWallNs) / 1_000_000_000.0))
                : (1.0 / 30.0)
            lastFrameWallNs = captureNs
            let omega = 12.5
            let x0 = logZoomPos - logTarget
            let e = exp(-omega * dtSec)
            let c = logZoomVel + omega * x0
            let xNext = (x0 + c * dtSec) * e
            let vNext = (logZoomVel - omega * c * dtSec) * e
            if abs(xNext) < 0.0012 && abs(vNext) < 0.005 {
                logZoomPos = logTarget
                logZoomVel = 0.0
                smoothedZoom = clampedTargetZoom
            } else {
                logZoomPos = logTarget + xNext
                logZoomVel = vNext
                smoothedZoom = CGFloat(max(1.0, min(20.0, exp(logZoomPos))))
            }
        }

        guard let fh = fileHandle else { return }
        guard let rendered = renderVideoFrame(cg, zoom: smoothedZoom),
              let jpegData = Self.encodeJPEG(rendered, quality: jpegQuality),
              !jpegData.isEmpty else {
            return
        }

        let offset = ftypByteLength + 16 + mdatPayloadBytes
        writeBuffer.append(jpegData)
        if writeBuffer.count >= 262_144 {
            do {
                try fh.write(contentsOf: writeBuffer)
                writeBuffer.removeAll(keepingCapacity: true)
            } catch {
                writeBuffer.removeLast(min(jpegData.count, writeBuffer.count))
                MtkCameraHALBridge.appendVideoDebugLog("write frame error: \(error.localizedDescription)")
                return
            }
        }

        let elapsedNs: UInt64 = (captureNs > startWallNs + pausedNs) ? (captureNs - startWallNs - pausedNs) : 0
        var t600 = UInt32(min(UInt64(UInt32.max - 1), (elapsedNs * 600) / 1_000_000_000))
        if let prev = frameTimes600.last, t600 <= prev {
            t600 = prev &+ 1
        }

        if firstThumbnail == nil {
            firstThumbnail = rendered
        }
        frameOffsets.append(offset)
        frameSizes.append(UInt32(jpegData.count))
        frameTimes600.append(t600)
        mdatPayloadBytes &+= UInt64(jpegData.count)
    }

    private func openOutputFile(width: Int, height: Int) -> Bool {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("MiuiCam", isDirectory: true)
            ?? URL(fileURLWithPath: "/private/var/tmp/MiuiCam", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let ms = Int64((Date().timeIntervalSince1970 * 1000.0).rounded())
        let url = dir.appendingPathComponent("VID_\(ms).mov")
        try? FileManager.default.removeItem(at: url)
        FileManager.default.createFile(atPath: url.path, contents: nil)

        guard let fh = try? FileHandle(forWritingTo: url) else {
            MtkCameraHALBridge.appendVideoDebugLog("openOutputFile failed for \(url.path)")
            return false
        }

        // QuickTime `ftyp` atom: major='qt  ', minor=0x00000200, compatible=['qt  ']
        var ftypPayload = Data()
        ftypPayload.append(contentsOf: "qt  ".utf8)
        Self.appendBE32(&ftypPayload, 0x0000_0200)
        ftypPayload.append(contentsOf: "qt  ".utf8)
        let ftyp = Self.makeAtom("ftyp", payload: ftypPayload)

        // 16-byte `wide` + `mdat` placeholder (standard Apple QuickTime layout)
        var placeholder = Data()
        Self.appendBE32(&placeholder, 8)
        placeholder.append(contentsOf: "wide".utf8)
        Self.appendBE32(&placeholder, 8)
        placeholder.append(contentsOf: "mdat".utf8)

        do {
            try fh.write(contentsOf: ftyp)
            try fh.write(contentsOf: placeholder)
        } catch {
            try? fh.close()
            try? FileManager.default.removeItem(at: url)
            MtkCameraHALBridge.appendVideoDebugLog("header write failed: \(error.localizedDescription)")
            return false
        }

        self.fileHandle = fh
        self.outputURL = url
        self.ftypByteLength = UInt64(ftyp.count)
        self.mdatPayloadBytes = 0
        self.videoWidth = width
        self.videoHeight = height
        self.reusableCtx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        )
        // Fast NEON bilinear (.low) takes ~2ms vs ~30ms for .high Lanczos, keeping 30fps rock-solid during zoom!
        self.reusableCtx?.interpolationQuality = .low
        self.writeBuffer.removeAll(keepingCapacity: true)
        self.writeBuffer.reserveCapacity(327_680)
        return true
    }

    private func cleanupFile(deleteFile: Bool) {
        if let fh = fileHandle {
            try? fh.close()
        }
        if deleteFile, let url = outputURL {
            try? FileManager.default.removeItem(at: url)
        }
        fileHandle = nil
        outputURL = nil
        reusableCtx = nil
        writeBuffer.removeAll(keepingCapacity: true)
        mdatPayloadBytes = 0
        frameOffsets.removeAll(keepingCapacity: true)
        frameSizes.removeAll(keepingCapacity: true)
        frameTimes600.removeAll(keepingCapacity: true)
    }

    /// Renders `cg` into constant `(videoWidth, videoHeight)` using exact floating-point sub-pixel transform
    /// (zero integer pixel-snap jitter during smooth zoom glides).
    private func renderVideoFrame(_ cg: CGImage, zoom: CGFloat) -> CGImage? {
        let w = CGFloat(cg.width)
        let h = CGFloat(cg.height)
        let tw = CGFloat(videoWidth)
        let th = CGFloat(videoHeight)
        let z = max(1.0, min(20.0, zoom))

        // Fast zero-copy path when 1.0x and dimensions already match exactly
        if z <= 1.001 && cg.width == videoWidth && cg.height == videoHeight {
            return cg
        }

        let targetRatio = th / max(1.0, tw)
        var baseW = w
        var baseH = h
        if baseH / baseW > targetRatio {
            baseH = baseW * targetRatio
        } else {
            baseW = baseH / targetRatio
        }
        let cw = max(16.0, baseW / z)
        let ch = max(16.0, baseH / z)
        let cropX = (w - cw) * 0.5
        let cropY = (h - ch) * 0.5

        guard let ctx = reusableCtx else { return cg }
        let sx = tw / cw
        let sy = th / ch
        let drawRect = CGRect(
            x: -cropX * sx,
            y: -cropY * sy,
            width: w * sx,
            height: h * sy
        )
        ctx.draw(cg, in: drawRect)
        return ctx.makeImage() ?? cg
    }

    private static func encodeJPEG(_ cg: CGImage, quality: CGFloat) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else {
            return UIImage(cgImage: cg).jpegData(compressionQuality: quality)
        }
        let opts: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality
        ]
        CGImageDestinationAddImage(dest, cg, opts as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            return UIImage(cgImage: cg).jpegData(compressionQuality: quality)
        }
        return data as Data
    }

    private static func computeOutputSize(from cg: CGImage, aspect: CameraAspectRatio) -> (width: Int, height: Int) {
        var cw = CGFloat(cg.width)
        var ch = CGFloat(cg.height)
        if let ratio = aspect.portraitHeightToWidth {
            if ch / cw > ratio {
                ch = cw * ratio
            } else {
                cw = ch / ratio
            }
        }
        let w = max(64, Int(cw) & ~1)
        let h = max(64, Int(ch) & ~1)
        return (w, h)
    }

    // MARK: - Spec-Compliant QuickTime `moov` Builder (`Photo - JPEG`)

    private static func buildMoovAtom(
        width: Int,
        height: Int,
        offsets: [UInt64],
        sizes: [UInt32],
        times600: [UInt32],
        frameQuantum: UInt32
    ) -> Data {
        let timescale: UInt32 = 600
        let count = sizes.count

        // Quantize per-frame durations onto a clean 30 FPS (20 ticks) or 60 FPS (10 ticks) grid with zero drift
        let quantum: UInt32 = max(10, frameQuantum)
        var durations: [UInt32] = []
        durations.reserveCapacity(count)
        if count == 1 {
            durations.append(quantum)
        } else {
            var qCursor: UInt32 = 0
            var sumDur: UInt64 = 0
            for i in 0..<(count - 1) {
                let targetEnd = times600[i + 1]
                let rawSteps = Int64(targetEnd) - Int64(qCursor)
                let steps = max(1, (rawSteps + Int64(quantum / 2)) / Int64(quantum))
                let dur = UInt32(min(60, steps)) * quantum
                durations.append(dur)
                qCursor &+= dur
                sumDur += UInt64(dur)
            }
            let avgSteps = max(1, (sumDur / UInt64(count - 1) + UInt64(quantum / 2)) / UInt64(quantum))
            durations.append(UInt32(min(6, avgSteps)) * quantum)
        }
        let totalDuration: UInt32 = durations.reduce(0) { $0 &+ $1 }

        // QuickTime epoch: seconds since 1904-01-01 00:00:00 UTC
        let qtEpochSec = Date().timeIntervalSince1970 + 2_082_844_800.0
        let qtTime: UInt32 = qtEpochSec > 0 ? UInt32(min(Double(UInt32.max), qtEpochSec)) : 0

        var identityMatrix = Data()
        let matrixVals: [UInt32] = [0x0001_0000, 0, 0, 0, 0x0001_0000, 0, 0, 0, 0x4000_0000]
        for v in matrixVals { appendBE32(&identityMatrix, v) }

        // mvhd
        var mvhdP = Data()
        appendBE32(&mvhdP, 0) // version + flags
        appendBE32(&mvhdP, qtTime)
        appendBE32(&mvhdP, qtTime)
        appendBE32(&mvhdP, timescale)
        appendBE32(&mvhdP, totalDuration)
        appendBE32(&mvhdP, 0x0001_0000) // rate 1.0
        appendBE16(&mvhdP, 0x0100)      // volume 1.0
        mvhdP.append(Data(count: 10))   // reserved
        mvhdP.append(identityMatrix)
        mvhdP.append(Data(count: 24))   // pre_defined
        appendBE32(&mvhdP, 2)           // next_track_ID
        let mvhd = makeAtom("mvhd", payload: mvhdP)

        // tkhd (flags=0x00000F: enabled | in_movie | in_preview | in_poster)
        var tkhdP = Data()
        appendBE32(&tkhdP, 0x0000_000F)
        appendBE32(&tkhdP, qtTime)
        appendBE32(&tkhdP, qtTime)
        appendBE32(&tkhdP, 1) // track_ID
        appendBE32(&tkhdP, 0) // reserved
        appendBE32(&tkhdP, totalDuration)
        tkhdP.append(Data(count: 8)) // reserved
        appendBE16(&tkhdP, 0) // layer
        appendBE16(&tkhdP, 0) // alternate_group
        appendBE16(&tkhdP, 0) // volume
        appendBE16(&tkhdP, 0) // reserved
        tkhdP.append(identityMatrix)
        appendBE32(&tkhdP, UInt32(width) << 16)
        appendBE32(&tkhdP, UInt32(height) << 16)
        let tkhd = makeAtom("tkhd", payload: tkhdP)

        // mdhd
        var mdhdP = Data()
        appendBE32(&mdhdP, 0)
        appendBE32(&mdhdP, qtTime)
        appendBE32(&mdhdP, qtTime)
        appendBE32(&mdhdP, timescale)
        appendBE32(&mdhdP, totalDuration)
        appendBE16(&mdhdP, 0x55C4) // language "und"
        appendBE16(&mdhdP, 0)      // quality
        let mdhd = makeAtom("mdhd", payload: mdhdP)

        // Media hdlr ('mhlr' / 'vide')
        let mediaName = Array("Core Media Video".utf8)
        var hdlrP = Data()
        appendBE32(&hdlrP, 0)
        hdlrP.append(contentsOf: "mhlr".utf8)
        hdlrP.append(contentsOf: "vide".utf8)
        appendBE32(&hdlrP, 0); appendBE32(&hdlrP, 0); appendBE32(&hdlrP, 0)
        hdlrP.append(UInt8(mediaName.count))
        hdlrP.append(contentsOf: mediaName)
        let hdlr = makeAtom("hdlr", payload: hdlrP)

        // vmhd
        var vmhdP = Data()
        appendBE32(&vmhdP, 1) // version=0, flags=1
        appendBE16(&vmhdP, 0); appendBE16(&vmhdP, 0); appendBE16(&vmhdP, 0); appendBE16(&vmhdP, 0)
        let vmhd = makeAtom("vmhd", payload: vmhdP)

        // Data hdlr ('dhlr' / 'alis')
        let dataName = Array("Core Media Data Handler".utf8)
        var dhdlrP = Data()
        appendBE32(&dhdlrP, 0)
        dhdlrP.append(contentsOf: "dhlr".utf8)
        dhdlrP.append(contentsOf: "alis".utf8)
        appendBE32(&dhdlrP, 0); appendBE32(&dhdlrP, 0); appendBE32(&dhdlrP, 0)
        dhdlrP.append(UInt8(dataName.count))
        dhdlrP.append(contentsOf: dataName)
        let dhdlr = makeAtom("hdlr", payload: dhdlrP)

        // dinf -> dref -> alis (self-contained)
        var alisP = Data()
        appendBE32(&alisP, 1)
        let alis = makeAtom("alis", payload: alisP)
        var drefP = Data()
        appendBE32(&drefP, 0)
        appendBE32(&drefP, 1)
        drefP.append(alis)
        let dinf = makeAtom("dinf", payload: makeAtom("dref", payload: drefP))

        // stsd -> 'jpeg' (Photo - JPEG) + colr ('nclc', BT.709 / SMPTE-170M)
        var colrP = Data()
        colrP.append(contentsOf: "nclc".utf8)
        appendBE16(&colrP, 1); appendBE16(&colrP, 1); appendBE16(&colrP, 6)
        let colr = makeAtom("colr", payload: colrP)

        let compBytes = Array("Photo - JPEG".utf8)
        var jpegP = Data()
        jpegP.append(Data(count: 6))    // reserved
        appendBE16(&jpegP, 1)           // data_reference_index
        appendBE16(&jpegP, 0); appendBE16(&jpegP, 0) // version, revision
        jpegP.append(contentsOf: "appl".utf8)        // vendor
        appendBE32(&jpegP, 0)           // temporal quality
        appendBE32(&jpegP, 512)         // spatial quality
        appendBE16(&jpegP, UInt16(width))
        appendBE16(&jpegP, UInt16(height))
        appendBE32(&jpegP, 0x0048_0000) // 72 dpi H
        appendBE32(&jpegP, 0x0048_0000) // 72 dpi V
        appendBE32(&jpegP, 0)           // data_size
        appendBE16(&jpegP, 1)           // frame_count
        jpegP.append(UInt8(compBytes.count))
        jpegP.append(contentsOf: compBytes)
        jpegP.append(Data(count: max(0, 31 - compBytes.count)))
        appendBE16(&jpegP, 24)          // depth
        appendBE16(&jpegP, 0xFFFF)      // color_table_id (-1)
        jpegP.append(colr)
        let jpegEntry = makeAtom("jpeg", payload: jpegP)

        var stsdP = Data()
        appendBE32(&stsdP, 0)
        appendBE32(&stsdP, 1)
        stsdP.append(jpegEntry)
        let stsd = makeAtom("stsd", payload: stsdP)

        // stts (run-length encoded sample durations)
        var runs: [(UInt32, UInt32)] = []
        for d in durations {
            if let last = runs.last, last.1 == d {
                runs[runs.count - 1].0 += 1
            } else {
                runs.append((1, d))
            }
        }
        var sttsP = Data()
        appendBE32(&sttsP, 0)
        appendBE32(&sttsP, UInt32(runs.count))
        for (cnt, dur) in runs {
            appendBE32(&sttsP, cnt)
            appendBE32(&sttsP, dur)
        }
        let stts = makeAtom("stts", payload: sttsP)

        // stsc (1 sample per chunk)
        var stscP = Data()
        appendBE32(&stscP, 0)
        appendBE32(&stscP, 1)
        appendBE32(&stscP, 1)
        appendBE32(&stscP, 1)
        appendBE32(&stscP, 1)
        let stsc = makeAtom("stsc", payload: stscP)

        // stsz
        var stszP = Data()
        appendBE32(&stszP, 0)
        appendBE32(&stszP, 0)
        appendBE32(&stszP, UInt32(sizes.count))
        for s in sizes { appendBE32(&stszP, s) }
        let stsz = makeAtom("stsz", payload: stszP)

        // stco (32-bit offsets for < 4 GiB files, co64 for larger files)
        let use64 = (offsets.last ?? 0) > UInt64(UInt32.max)
        var chunkAtomP = Data()
        appendBE32(&chunkAtomP, 0)
        appendBE32(&chunkAtomP, UInt32(offsets.count))
        if use64 {
            for o in offsets { appendBE64(&chunkAtomP, o) }
        } else {
            for o in offsets { appendBE32(&chunkAtomP, UInt32(o)) }
        }
        let chunkAtom = makeAtom(use64 ? "co64" : "stco", payload: chunkAtomP)

        var stblP = Data()
        stblP.append(stsd); stblP.append(stts); stblP.append(stsc); stblP.append(stsz); stblP.append(chunkAtom)
        let stbl = makeAtom("stbl", payload: stblP)

        var minfP = Data()
        minfP.append(vmhd); minfP.append(dhdlr); minfP.append(dinf); minfP.append(stbl)
        let minf = makeAtom("minf", payload: minfP)

        var mdiaP = Data()
        mdiaP.append(mdhd); mdiaP.append(hdlr); mdiaP.append(minf)
        let mdia = makeAtom("mdia", payload: mdiaP)

        var trakP = Data()
        trakP.append(tkhd); trakP.append(mdia)
        let trak = makeAtom("trak", payload: trakP)

        var moovP = Data()
        moovP.append(mvhd); moovP.append(trak)
        return makeAtom("moov", payload: moovP)
    }

    private static func makeAtom(_ fourcc: String, payload: Data) -> Data {
        var out = Data(capacity: 8 + payload.count)
        appendBE32(&out, UInt32(8 + payload.count))
        out.append(contentsOf: fourcc.utf8.prefix(4))
        out.append(payload)
        return out
    }

    private static func appendBE16(_ data: inout Data, _ value: UInt16) {
        var v = value.bigEndian
        data.append(Data(bytes: &v, count: 2))
    }

    private static func appendBE32(_ data: inout Data, _ value: UInt32) {
        var v = value.bigEndian
        data.append(Data(bytes: &v, count: 4))
    }

    private static func appendBE64(_ data: inout Data, _ value: UInt64) {
        var v = value.bigEndian
        data.append(Data(bytes: &v, count: 8))
    }
}

// MARK: - Per-lens sensor orientation mapping (tanzanite physical mounting)

private enum LensSensorOrientation {
    /// Main rear S5KHM6: 90° CW portrait, non-mirrored (`videoOrientation = .portrait`, `isVideoMirrored = false`)
    case rearMain90CW
    /// Macro rear SC202V: mounted 180° relative to main -> 180° correction so preview & capture are upright & non-mirrored
    case rearMacro180
    /// Front OV20B40: upright mirrored selfie
    case frontMirrored
}

// MARK: - Thread-safe stream control state

private final class StreamWorkerState: @unchecked Sendable {
    struct Snapshot {
        let running: Bool
        let mode: Int32
        let orientation: LensSensorOrientation
        let zoom: CGFloat
        let aspectRatio: CameraAspectRatio
        let isVideoMode: Bool
        let isRecording: Bool
        let isRecordingPaused: Bool
        let evBias: Double
        let manualISO: Int?
        let manualShutterUs: Int?
        let manualWBKelvin: Int?
        let manualFocusPosition: Double?
        let focusPoint: CGPoint
        let afTriggerGen: UInt64
    }

    private let lock = NSLock()
    private var running: Bool = false
    private var mode: Int32 = 4
    private var orientation: LensSensorOrientation = .rearMain90CW
    private var zoom: CGFloat = 1.0
    private var aspectRatio: CameraAspectRatio = .fourByThree
    private var isVideoMode: Bool = false
    private var isRecording: Bool = false
    private var isRecordingPaused: Bool = false
    private var evBias: Double = 0.0
    private var manualISO: Int? = nil
    private var manualShutterUs: Int? = nil
    private var manualWBKelvin: Int? = nil
    private var manualFocusPosition: Double? = nil
    private var focusPoint: CGPoint = CGPoint(x: 0.5, y: 0.5)
    private var afTriggerGen: UInt64 = 0

    func setRunning(_ r: Bool, mode m: Int32, orientation o: LensSensorOrientation) {
        lock.lock()
        running = r
        mode = m
        orientation = o
        focusPoint = CGPoint(x: 0.5, y: 0.5)
        lock.unlock()
    }

    func setMode(_ m: Int32, orientation o: LensSensorOrientation) {
        lock.lock()
        mode = m
        orientation = o
        focusPoint = CGPoint(x: 0.5, y: 0.5)
        lock.unlock()
    }

    func setZoom(_ z: CGFloat) {
        lock.lock()
        zoom = z
        lock.unlock()
    }

    func setAspectRatio(_ ratio: CameraAspectRatio) {
        lock.lock()
        aspectRatio = ratio
        lock.unlock()
    }

    func setVideoMode(_ video: Bool) {
        lock.lock()
        isVideoMode = video
        lock.unlock()
    }

    func setRecording(_ rec: Bool, paused: Bool) {
        lock.lock()
        isRecording = rec
        isRecordingPaused = paused
        lock.unlock()
    }

    func setRecordingPaused(_ paused: Bool) {
        lock.lock()
        isRecordingPaused = paused
        lock.unlock()
    }

    func setPro(_ p: ProCameraParameters) {
        lock.lock()
        evBias = p.exposureBiasEV
        manualISO = p.iso
        manualShutterUs = p.shutterSeconds.map { max(100, Int(($0 * 1_000_000.0).rounded())) }
        manualWBKelvin = p.whiteBalanceKelvin
        manualFocusPosition = p.focusPosition
        lock.unlock()
    }

    func triggerFocus(at normalizedPoint: CGPoint) {
        lock.lock()
        manualISO = nil
        manualShutterUs = nil
        focusPoint = CGPoint(
            x: min(max(normalizedPoint.x, 0.12), 0.88),
            y: min(max(normalizedPoint.y, 0.12), 0.88)
        )
        afTriggerGen &+= 1
        lock.unlock()
    }

    func snapshot() -> Snapshot {
        lock.lock()
        let s = Snapshot(
            running: running,
            mode: mode,
            orientation: orientation,
            zoom: zoom,
            aspectRatio: aspectRatio,
            isVideoMode: isVideoMode,
            isRecording: isRecording,
            isRecordingPaused: isRecordingPaused,
            evBias: evBias,
            manualISO: manualISO,
            manualShutterUs: manualShutterUs,
            manualWBKelvin: manualWBKelvin,
            manualFocusPosition: manualFocusPosition,
            focusPoint: focusPoint,
            afTriggerGen: afTriggerGen
        )
        lock.unlock()
        return s
    }
}

// MARK: - Silent Soft-Ramped Coarse-to-Fine CDAF for S5KHM6 VCM (GT9764 / PD9302A)

private final class ContrastAFController {
    private enum Phase {
        case idle
        case coarse(index: Int, settle: Int, bestDac: Int32, bestScore: Double)
        case fine(targets: [Int32], index: Int, settle: Int, bestDac: Int32, bestScore: Double)
        case locked(dac: Int32, refScore: Double, refLuma: Double, prevLuma: Double, driftCount: Int, cooldown: Int)
        case manual(dac: Int32)
    }

    // Smooth, tight DAC sweep from far (~200) to close (~680) without banging mechanical end-stops
    private static let coarseSteps: [Int32] = [200, 270, 340, 410, 490, 580, 680]
    private static let settleFrames = 3
    private static let maxSilentStep: Int32 = 65

    private var phase: Phase = .idle
    private var currentDac: Int32 = 380
    private var desiredDac: Int32 = 380

    var isSweeping: Bool {
        switch phase {
        case .coarse, .fine: return true
        default: return false
        }
    }

    var statusLabel: String {
        switch phase {
        case .idle: return "AF:\(currentDac)"
        case .coarse, .fine: return "AF*\(currentDac)"
        case .locked(let dac, _, _, _, _, _): return "AF:\(dac)"
        case .manual(let dac): return "MF:\(dac)"
        }
    }

    func reset() {
        phase = .idle
        currentDac = 380
        desiredDac = 380
    }

    func setManual(dac: Int32) {
        let clamped = max(80, min(920, dac))
        currentDac = clamped
        desiredDac = clamped
        phase = .manual(dac: clamped)
    }

    func triggerSweep() {
        // Start from whichever end of the sweep is closer to currentDac to minimize VCM travel noise
        let first = Self.coarseSteps[0]
        desiredDac = first
        phase = .coarse(index: 0, settle: -1, bestDac: currentDac, bestScore: -1.0)
    }

    /// Soft-ramps VCM by at most `maxSilentStep` DAC per frame so the voice coil glides silently.
    private func rampStepIfNeeded() -> Int32? {
        let diff = desiredDac - currentDac
        if diff == 0 {
            return nil
        }
        if abs(diff) <= Self.maxSilentStep {
            currentDac = desiredDac
        } else {
            currentDac += (diff > 0) ? Self.maxSilentStep : -Self.maxSilentStep
        }
        return currentDac
    }

    /// Advances the CDAF state machine on each received frame and returns a new DAC to write if changed.
    func step(sharpness: Double, roiLuma: Double) -> Int32? {
        // Finish any soft-ramp glide before measuring sharpness
        if let stepped = rampStepIfNeeded() {
            return stepped
        }

        switch phase {
        case .idle, .manual:
            return nil

        case .coarse(let idx, let settle, var bestDac, var bestScore):
            if settle < 0 {
                desiredDac = Self.coarseSteps[idx]
                phase = .coarse(index: idx, settle: 0, bestDac: bestDac, bestScore: bestScore)
                return rampStepIfNeeded()
            }
            if settle < Self.settleFrames - 1 {
                phase = .coarse(index: idx, settle: settle + 1, bestDac: bestDac, bestScore: bestScore)
                return nil
            }
            let cur = Self.coarseSteps[idx]
            if sharpness > bestScore {
                bestScore = sharpness
                bestDac = cur
            }
            let nextIdx = idx + 1
            if nextIdx < Self.coarseSteps.count {
                desiredDac = Self.coarseSteps[nextIdx]
                phase = .coarse(index: nextIdx, settle: 0, bestDac: bestDac, bestScore: bestScore)
                return rampStepIfNeeded()
            }
            // Refine gently around bestCoarse in ±20 DAC increments
            let offsets: [Int32] = [-40, -20, 0, 20, 40]
            var fineTargets: [Int32] = []
            for off in offsets {
                let cand = max(140, min(780, bestDac + off))
                if !fineTargets.contains(cand) {
                    fineTargets.append(cand)
                }
            }
            desiredDac = fineTargets[0]
            phase = .fine(targets: fineTargets, index: 0, settle: 0, bestDac: bestDac, bestScore: bestScore)
            return rampStepIfNeeded()

        case .fine(let targets, let idx, let settle, var bestDac, var bestScore):
            if settle < Self.settleFrames - 1 {
                phase = .fine(targets: targets, index: idx, settle: settle + 1, bestDac: bestDac, bestScore: bestScore)
                return nil
            }
            let cur = targets[idx]
            if sharpness > bestScore {
                bestScore = sharpness
                bestDac = cur
            }
            let nextIdx = idx + 1
            if nextIdx < targets.count {
                desiredDac = targets[nextIdx]
                phase = .fine(targets: targets, index: nextIdx, settle: 0, bestDac: bestDac, bestScore: bestScore)
                return rampStepIfNeeded()
            }
            // Smoothly glide to peak sharpness DAC and stay stably locked
            desiredDac = bestDac
            phase = .locked(
                dac: bestDac,
                refScore: max(bestScore, 1e-6),
                refLuma: roiLuma,
                prevLuma: roiLuma,
                driftCount: 0,
                cooldown: 120
            )
            return rampStepIfNeeded()

        case .locked(let dac, let refScore, let refLuma, let prevLuma, let driftCount, let cooldown):
            if cooldown > 0 {
                phase = .locked(dac: dac, refScore: refScore, refLuma: refLuma, prevLuma: roiLuma, driftCount: 0, cooldown: cooldown - 1)
                return nil
            }
            // Only consider refocussing if camera is steady AND focus/scene drastically changed
            let isSteady = abs(roiLuma - prevLuma) < 8.0
            let majorBlur = sharpness < refScore * 0.45
            let majorSceneShift = abs(roiLuma - refLuma) > max(45.0, refLuma * 0.50)
            if isSteady && (majorBlur || majorSceneShift) {
                let nextDrift = driftCount + 1
                if nextDrift >= 18 {
                    let first = Self.coarseSteps[0]
                    desiredDac = first
                    phase = .coarse(index: 0, settle: 0, bestDac: dac, bestScore: -1.0)
                    return rampStepIfNeeded()
                }
                phase = .locked(dac: dac, refScore: refScore, refLuma: refLuma, prevLuma: roiLuma, driftCount: nextDrift, cooldown: 0)
            } else {
                phase = .locked(dac: dac, refScore: refScore, refLuma: refLuma, prevLuma: roiLuma, driftCount: 0, cooldown: 0)
            }
            return nil
        }
    }
}

// MARK: - struct hakios_camera_frame parser (120 bytes, 4-byte pad before sequence @ +40)

private struct MtkRawFrameHeader {
    let isValid: Bool
    let headerBytes: UInt32
    let width: UInt32
    let height: UInt32
    let stride: UInt32
    let format: UInt32
    let bayer: UInt32
    let sequence: UInt64

    static func parse(from buf: [UInt8]) -> MtkRawFrameHeader {
        guard buf.count >= 56 else {
            return MtkRawFrameHeader(isValid: false, headerBytes: 0, width: 0, height: 0, stride: 0, format: 0, bayer: 0, sequence: 0)
        }
        let magicOk = buf[0] == 0x52 && buf[1] == 0x57 && buf[2] == 0x46 && buf[3] == 0x52 &&
                      buf[4] == 0x41 && buf[5] == 0x4d && buf[6] == 0x45 && buf[7] == 0x31 // "RWFRAME1"
        func u32(_ off: Int) -> UInt32 {
            UInt32(buf[off]) | (UInt32(buf[off + 1]) << 8) | (UInt32(buf[off + 2]) << 16) | (UInt32(buf[off + 3]) << 24)
        }
        let seqLo = UInt64(u32(40))
        let seqHi = UInt64(u32(44))
        return MtkRawFrameHeader(
            isValid: magicOk,
            headerBytes: u32(8),
            width: u32(12),
            height: u32(16),
            stride: u32(20),
            format: u32(24),
            bayer: u32(28),
            sequence: seqLo | (seqHi << 32)
        )
    }
}

// MARK: - Fast Fixed-Point MTK-LSB-10 Half-Res Bayer Demosaic + 3x3 CCM + AWB + AE + Sharpness

private final class FastBayerISP {
    struct Output {
        let outWidth: Int
        let outHeight: Int
        let meanLuma: Double
        let roiSharpness: Double
        let roiLuma: Double
    }

    // 10-bit (0..1023) -> 8-bit sRGB OETF + black-point haze removal + filmic contrast S-curve LUT
    private let gammaLUT: [UInt8]
    private var prevRowG: [Int] = []
    private var prev2RowG: [Int] = []
    private var emaRGain: Double = 1.65
    private var emaBGain: Double = 1.85
    private var emaDigitalGain: Double = 1.0
    private var curExposure: Int32 = 2600
    private var curGain: Int32 = 4

    init() {
        var lut = [UInt8](repeating: 0, count: 1024)
        for i in 0..<1024 {
            // Subtle black-point crush (0.5%) removes milky black-level haze
            let lin = Double(i) / 1023.0
            let x = max(0.0, (lin - 0.005) / 0.995)
            // Exact sRGB OETF (linear shadow toe keeps blacks clean, not muddy)
            let srgb: Double
            if x <= 0.0031308 {
                srgb = 12.92 * x
            } else {
                srgb = 1.055 * pow(x, 1.0 / 2.4) - 0.055
            }
            // Monotonic HyperOS-style contrast S-curve (a=0.055 -> slope >= 0.65 everywhere)
            let curved = srgb + 0.055 * sin(2.0 * Double.pi * (srgb - 0.5))
            lut[i] = UInt8(min(255, max(0, Int((curved * 255.0).rounded()))))
        }
        self.gammaLUT = lut
    }

    func reset() {
        emaRGain = 1.65
        emaBGain = 1.85
        emaDigitalGain = 1.0
        curExposure = 2600
        curGain = 4
    }

    func stepAutoExposure(meanLuma: Double, evBias: Double, mode: Int32, preferFastShutter: Bool = false) {
        let target = 270.0 * pow(2.0, max(-2.0, min(2.0, evBias)))
        let luma = max(4.0, meanLuma)
        let ratio = target / luma
        if ratio > 0.86 && ratio < 1.16 {
            return
        }
        let maxExp: Double
        switch mode {
        case 1: maxExp = 820.0   // OV20B40 720p
        case 3: maxExp = 2200.0  // SC202V 1600x1200
        default:
            // In Video mode cap shutter at ~1/60s (3100 lines -> 60 FPS sensor cadence, 2x less motion blur/jello);
            // in Photo mode allow full 33.3 ms (6200 lines) for cleaner low-light stills.
            maxExp = preferFastShutter ? 3100.0 : 6200.0
        }

        // Damped update to avoid oscillation
        let step = 1.0 + (ratio - 1.0) * 0.48
        var total = Double(curExposure) * Double(curGain + 1) * step
        total = max(48.0, min(maxExp * 16.0, total))

        if total <= maxExp {
            curGain = 0
            curExposure = Int32(max(24, min(Int(maxExp), Int(total))))
        } else {
            let g = min(15, max(1, Int(total / maxExp)))
            curGain = Int32(g)
            curExposure = Int32(max(240, min(Int(maxExp), Int(total / Double(g + 1)))))
        }
        var gVal = curGain
        var eVal = curExposure
        _ = "kern.hakios.cam_gain".withCString { sysctlbyname($0, nil, nil, &gVal, MemoryLayout<Int32>.size) }
        _ = "kern.hakios.cam_exposure".withCString { sysctlbyname($0, nil, nil, &eVal, MemoryLayout<Int32>.size) }
    }

    func demosaicPortrait(
        raw: [UInt8],
        headerBytes: Int,
        width: Int,
        height: Int,
        stride: Int,
        bayer: Int,
        orientation: LensSensorOrientation,
        evBias: Double,
        manualWBKelvin: Int?,
        focusROI: CGPoint,
        rgbaOut: inout [UInt8]
    ) -> Output {
        // Half-res landscape dimensions
        let hw = width >> 1
        let hh = height >> 1
        // Portrait output (rotated 90° CW for rear, 270° + mirrored for front)
        let outW = hh
        let outH = hw
        let needed = outW * outH * 4
        if rgbaOut.count < needed {
            rgbaOut = [UInt8](repeating: 255, count: needed)
        }
        if prevRowG.count < hw {
            prevRowG = [Int](repeating: 0, count: hw)
        }
        if prev2RowG.count < hw {
            prev2RowG = [Int](repeating: 0, count: hw)
        }

        // Focus ROI bounds in portrait coordinates (32% x 32% window centered on focusROI)
        let fx = Double(min(max(focusROI.x, 0.12), 0.88))
        let fy = Double(min(max(focusROI.y, 0.12), 0.88))
        let roiDxMin = max(1, Int((fx - 0.16) * Double(outW)))
        let roiDxMax = min(outW - 2, Int((fx + 0.16) * Double(outW)))
        let roiDyMin = max(1, Int((fy - 0.16) * Double(outH)))
        let roiDyMax = min(outH - 2, Int((fy + 0.16) * Double(outH)))

        let groupsPerRow = width >> 2 // 4 pixels per 5 bytes
        let blc = 64
        let evScale = pow(2.0, max(-1.5, min(1.5, evBias))) * emaDigitalGain

        let activeRGain: Double
        let activeBGain: Double
        if let kelvin = manualWBKelvin {
            let k = Double(min(8000, max(2400, kelvin)))
            let t = (k - 5500.0) / 2500.0 // -1.24 (warm) .. +1.0 (cool)
            activeRGain = max(0.75, min(3.2, 1.65 * (1.0 - t * 0.35)))
            activeBGain = max(0.75, min(3.2, 1.85 * (1.0 + t * 0.40)))
        } else {
            activeRGain = emaRGain
            activeBGain = emaBGain
        }

        let rMul = Int((activeRGain * evScale * 256.0).rounded())
        let gMul = Int((1.0 * evScale * 256.0).rounded())
        let bMul = Int((activeBGain * evScale * 256.0).rounded())

        var sumR: Int64 = 0
        var sumG: Int64 = 0
        var sumB: Int64 = 0
        var awbCnt: Int64 = 0
        var lumaSum: Int64 = 0
        var lumaCnt: Int64 = 0

        var gradSqSum: Int64 = 0
        var roiGSum: Int64 = 0
        var roiCnt: Int64 = 0

        raw.withUnsafeBufferPointer { srcBuf in
            rgbaOut.withUnsafeMutableBufferPointer { dstBuf in
                gammaLUT.withUnsafeBufferPointer { lut in
                    prevRowG.withUnsafeMutableBufferPointer { prevRow in
                        prev2RowG.withUnsafeMutableBufferPointer { prev2Row in
                            guard let src = srcBuf.baseAddress,
                                  let dst = dstBuf.baseAddress,
                                  let gLut = lut.baseAddress,
                                  let pRow = prevRow.baseAddress,
                                  let p2Row = prev2Row.baseAddress else { return }

                            for hy in 0..<hh {
                                let row0 = src.advanced(by: headerBytes + (hy * 2) * stride)
                                let row1 = src.advanced(by: headerBytes + (hy * 2 + 1) * stride)
                                // Per-lens portrait destination column:
                                // - Main rear (90° CW):  dx = hh - 1 - hy, dy = lx
                                // - Macro rear (+180°):  dx = hy,          dy = hw - 1 - lx
                                // - Front mirrored:      dx = hh - 1 - hy, dy = hw - 1 - lx
                                let dx = (orientation == .rearMacro180) ? hy : (hh - 1 - hy)
                                let inRoiX = (dx >= roiDxMin && dx <= roiDxMax)
                                var prevColG = 0
                                var prev2ColG = 0

                                for gx in 0..<groupsPerRow {
                                    let off = gx * 5
                                    let a0 = Int(row0[off]), a1 = Int(row0[off + 1]), a2 = Int(row0[off + 2]),
                                        a3 = Int(row0[off + 3]), a4 = Int(row0[off + 4])
                                    let c0 = Int(row1[off]), c1 = Int(row1[off + 1]), c2 = Int(row1[off + 2]),
                                        c3 = Int(row1[off + 3]), c4 = Int(row1[off + 4])

                                    let r0p0 = a0 | ((a1 & 0x03) << 8)
                                    let r0p1 = (a1 >> 2) | ((a2 & 0x0f) << 6)
                                    let r0p2 = (a2 >> 4) | ((a3 & 0x3f) << 4)
                                    let r0p3 = (a3 >> 6) | (a4 << 2)

                                    let r1p0 = c0 | ((c1 & 0x03) << 8)
                                    let r1p1 = (c1 >> 2) | ((c2 & 0x0f) << 6)
                                    let r1p2 = (c2 >> 4) | ((c3 & 0x3f) << 4)
                                    let r1p3 = (c3 >> 6) | (c4 << 2)

                                    let pairs: ((Int, Int, Int, Int), (Int, Int, Int, Int)) = (
                                        (r0p0, r0p1, r1p0, r1p1),
                                        (r0p2, r0p3, r1p2, r1p3)
                                    )

                                    for sub in 0..<2 {
                                        let q = (sub == 0) ? pairs.0 : pairs.1
                                        let q00 = max(0, q.0 - blc)
                                        let q01 = max(0, q.1 - blc)
                                        let q10 = max(0, q.2 - blc)
                                        let q11 = max(0, q.3 - blc)

                                        let rRaw: Int
                                        let gRaw: Int
                                        let bRaw: Int
                                        switch bayer {
                                        case 0: // RGGB
                                            rRaw = q00; gRaw = (q01 + q10) >> 1; bRaw = q11
                                        case 1: // GRBG
                                            rRaw = q01; gRaw = (q00 + q11) >> 1; bRaw = q10
                                        case 2: // GBRG (S5KHM6)
                                            rRaw = q10; gRaw = (q00 + q11) >> 1; bRaw = q01
                                        default: // 3 = BGGR (OV20B40, SC202V)
                                            rRaw = q11; gRaw = (q01 + q10) >> 1; bRaw = q00
                                        }

                                        let lx = (gx << 1) + sub
                                        let dy = (orientation == .rearMain90CW) ? lx : (hw - 1 - lx)

                                        // Filtered AWB & AE metering (1/64 subsample)
                                        if (hy & 7) == 0 && (gx & 7) == 0 && sub == 0 {
                                            lumaSum += Int64(gRaw)
                                            lumaCnt += 1
                                            if gRaw >= 18 && gRaw <= 840 && rRaw >= 10 && rRaw <= 840 && bRaw >= 10 && bRaw <= 840 {
                                                sumR += Int64(rRaw)
                                                sumG += Int64(gRaw)
                                                sumB += Int64(bRaw)
                                                awbCnt += 1
                                            }
                                        }

                                        // 2-pixel Brenner gradient sharpness inside focus ROI (noise-immune optical peak)
                                        if inRoiX && dy >= roiDyMin && dy <= roiDyMax && hy >= 2 && lx >= 2 {
                                            let dgX = abs(gRaw - prev2ColG)
                                            let dgY = abs(gRaw - p2Row[lx])
                                            if dgX > 6 { gradSqSum += Int64(dgX * dgX) }
                                            if dgY > 6 { gradSqSum += Int64(dgY * dgY) }
                                            roiGSum += Int64(gRaw)
                                            roiCnt += 1
                                        }
                                        p2Row[lx] = pRow[lx]
                                        pRow[lx] = gRaw
                                        prev2ColG = prevColG
                                        prevColG = gRaw

                                        let rWb = (rRaw * rMul) >> 8
                                        let gWb = (gRaw * gMul) >> 8
                                        let bWb = (bRaw * bMul) >> 8

                                        var rCcm = (416 * rWb - 124 * gWb - 36 * bWb) >> 8
                                        var gCcm = (-52 * rWb + 368 * gWb - 60 * bWb) >> 8
                                        var bCcm = (-18 * rWb - 134 * gWb + 408 * bWb) >> 8

                                        if rCcm < 0 { rCcm = 0 } else if rCcm > 1023 { rCcm = 1023 }
                                        if gCcm < 0 { gCcm = 0 } else if gCcm > 1023 { gCcm = 1023 }
                                        if bCcm < 0 { bCcm = 0 } else if bCcm > 1023 { bCcm = 1023 }

                                        let dstOff = (dy * outW + dx) * 4
                                        dst[dstOff]     = gLut[rCcm]
                                        dst[dstOff + 1] = gLut[gCcm]
                                        dst[dstOff + 2] = gLut[bCcm]
                                        dst[dstOff + 3] = 255
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        let meanLuma = Double(lumaSum) / Double(max(1, lumaCnt))

        // Midtone-filtered Gray-World AWB update (with tiny +3% R/B magenta balance against CMOS green bias)
        if manualWBKelvin == nil && awbCnt >= 16 {
            let cnt = Double(awbCnt)
            let mr = Double(sumR) / cnt
            let mg = Double(sumG) / cnt
            let mb = Double(sumB) / cnt
            if mg > 12.0 && mr > 6.0 && mb > 6.0 {
                let newR = min(3.2, max(0.72, (mg / mr) * 1.03))
                let newB = min(3.2, max(0.72, (mg / mb) * 1.02))
                emaRGain = emaRGain * 0.72 + newR * 0.28
                emaBGain = emaBGain * 0.72 + newB * 0.28
            }
        }

        // Gentle adaptive digital lift for very dim scenes where hardware AE is near its ceiling
        let desiredDGain: Double
        if meanLuma > 8.0 && meanLuma < 215.0 && curGain >= 8 {
            desiredDGain = min(2.20, max(1.0, 215.0 / meanLuma))
        } else {
            desiredDGain = 1.0
        }
        emaDigitalGain = emaDigitalGain * 0.82 + desiredDGain * 0.18

        let roiMeanG = Double(roiGSum) / Double(max(1, roiCnt))
        let normDenom = Double(max(1, roiCnt)) * max(64.0, roiMeanG * roiMeanG)
        let roiSharpness = Double(gradSqSum) / normDenom

        return Output(
            outWidth: outW,
            outHeight: outH,
            meanLuma: meanLuma,
            roiSharpness: roiSharpness,
            roiLuma: roiMeanG
        )
    }
}

/// Smoothly interpolates preview zoom at 60 Hz with pure GPU `.scaleEffect` up to 4× (zero 1-pixel crop jiggle)
/// and fixed stepped pre-crop stages above 4× (keeping CoreAnimation layer scale <= 4× all the way to 20×).
private struct SmoothZoomImageView: View, Animatable {
    let image: CGImage
    var zoom: CGFloat

    var animatableData: CGFloat {
        get { zoom }
        set { zoom = newValue }
    }

    private func stagedFrameWithScale(_ cg: CGImage, zoom: CGFloat) -> (CGImage, CGFloat) {
        let z = max(1.0, min(20.0, zoom))
        // Pure GPU sub-pixel scale for 1x..4x (covers all 1x/2x/3x presets & typical video zooms with zero crop snap)
        guard z > 4.0 else { return (cg, z) }

        let cropStage: CGFloat
        if z <= 8.0 {
            cropStage = 2.0
        } else if z <= 16.0 {
            cropStage = 4.0
        } else {
            cropStage = 5.0
        }
        let w = CGFloat(cg.width)
        let h = CGFloat(cg.height)
        let cw = max(16.0, floor(w / cropStage))
        let ch = max(16.0, floor(h / cropStage))
        let rect = CGRect(
            x: floor((w - cw) * 0.5),
            y: floor((h - ch) * 0.5),
            width: cw,
            height: ch
        )
        guard let cropped = cg.cropping(to: rect) else { return (cg, min(4.0, z)) }
        let achievedZoom = w / CGFloat(cropped.width)
        let gpuScale = min(4.2, max(1.0, z / max(1.0, achievedZoom)))
        return (cropped, gpuScale)
    }

    var body: some View {
        let (displayCG, gpuScale) = stagedFrameWithScale(image, zoom: zoom)
        Image(decorative: displayCG, scale: 1.0)
            .resizable()
            .scaledToFill()
            .scaleEffect(gpuScale)
            .clipped()
    }
}

private struct MtkHALPreviewView: View {
    @ObservedObject var model: MtkPreviewSurfaceModel

    var body: some View {
        ZStack {
            CamTheme.canvasBlack
            if let cg = model.currentFrame {
                SmoothZoomImageView(image: cg, zoom: model.zoomScale)
                    .animation(.interactiveSpring(response: 0.30, dampingFraction: 0.92), value: model.zoomScale)
            } else {
                VStack(spacing: 6) {
                    CamVectorIcon(DesignTokens.Icons.modePhoto, size: 32, color: DesignTokens.Colors.accentYellow)
                    Text(model.activeSensorName)
                        .font(DesignTokens.Typography.miSans(size: 12, weight: .semibold, monospacedDigits: true))
                        .foregroundColor(DesignTokens.Colors.textPrimary)
                    Text(model.statusLine)
                        .font(DesignTokens.Typography.miSans(size: 10.5, weight: .regular))
                        .foregroundColor(DesignTokens.Colors.textMuted48)
                }
            }
        }
    }
}
