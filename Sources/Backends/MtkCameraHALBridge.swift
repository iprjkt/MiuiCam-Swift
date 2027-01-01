import CoreGraphics
import Darwin
import Foundation
import SwiftUI
import UIKit

/// Wire contract between `MiuiCam-Swift` and optional `mtkcamd` userspace ISP daemon.
/// When `/dev/mtkcam0` is present directly (HakiOS MT6789 M3 kernel driver), `MtkCameraHALBridge`
/// streams live MTK-LSB-10 RAW10 frames directly from `/dev/mtkcam0` using `kern.hakios.cam_*`
/// sysctls and an integer fixed-point half-res Bayer demosaic + AE + AWB pipeline.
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
        maxZoom: 10.0,
        supportsRaw10: true,
        supportsMacroLens: true,
        sensorDescription: "MT6789 SENINF/CAMSV2 (S5KHM6 + OV20B40 + SC202V)",
        diagnosticsEndpoint: "/dev/mtkcam0"
    )

    public var isAvailable: Bool {
        access(Self.deviceNodePath, F_OK) == 0 || access(Self.daemonSocketPath, F_OK) == 0
    }

    private let surfaceModel = MtkPreviewSurfaceModel()
    private let streamQueue = DispatchQueue(label: "com.hakios.miuicamera.mtkstream", qos: .userInteractive)
    private let workerState = StreamWorkerState()

    private var activeSlot: Int = 0 // 0=cam0 S5KHM6, 1=cam1 OV20B40, 3=cam3 SC202V
    private var activeKernelMode: Int32 = 4 // 4=S5KHM6 1080p, 3=SC202V 1600x1200, 1=OV20B40 720p
    private var isStreaming: Bool = false
    private var lastZoom: CGFloat = 1.0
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
        let isFront = (activeSlot == 1)
        workerState.setRunning(true, mode: mode, isFront: isFront)

        streamQueue.async { [weak self] in
            self?.runStreamLoop()
        }
    }

    public func stopSession() {
        guard isStreaming else { return }
        isStreaming = false
        workerState.setRunning(false, mode: 0, isFront: false)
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
        surfaceModel.activeSensorName = newName
        _ = (mode, aspectRatio, videoQuality)

        if isStreaming && changed {
            surfaceModel.statusLine = "Switching to \(newName)..."
            workerState.setMode(newMode, isFront: newSlot == 1)
        }
    }

    public func setZoom(_ factor: CGFloat) {
        lastZoom = max(1.0, factor)
        surfaceModel.zoomScale = lastZoom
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
        _ = normalizedPoint
        workerState.triggerAEReset()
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
        let savedURL = Self.saveJPEG(finalImg)

        return CapturedMediaItem(
            mode: mode,
            fileURL: savedURL,
            summary: "\(surfaceModel.activeSensorName) • \(mode.rawValue)",
            thumbnailImage: finalImg
        )
    }

    public func startVideoRecording(quality: VideoQualityPreset) {
        _ = quality
    }

    public func stopVideoRecording() async -> CapturedMediaItem? {
        guard let frame = surfaceModel.currentFrame else { return nil }
        let savedURL = Self.saveJPEG(frame)
        return CapturedMediaItem(
            mode: .video,
            fileURL: savedURL,
            summary: "\(surfaceModel.activeSensorName) • Snapshot",
            thumbnailImage: frame
        )
    }

    // MARK: - Background Direct /dev/mtkcam0 Stream Loop

    nonisolated private func runStreamLoop() {
        var currentMode: Int32 = 0
        var lastSeq: UInt64 = 0
        var rawBuf = [UInt8](repeating: 0, count: 120 + 4_000_000)
        var rgbaBuf = [UInt8]()
        let isp = FastBayerISP()
        var framesInMode: Int = 0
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
                isp.reset()
                Self.writeSysctlInt("kern.hakios.cam_gain", value: 3)
                Self.writeSysctlInt("kern.hakios.cam_exposure", value: 800)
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

            // Read 120-byte struct hakios_camera_frame header first
            let hdrRead = rawBuf.withUnsafeMutableBytes { ptr -> Int in
                guard let base = ptr.baseAddress else { return -1 }
                return pread(fd, base, 120, 0)
            }
            if hdrRead < 56 {
                usleep(15_000)
                continue
            }

            let hdr = MtkRawFrameHeader.parse(from: rawBuf)
            guard hdr.isValid, hdr.width >= 64, hdr.height >= 64, hdr.stride >= hdr.width else {
                usleep(15_000)
                continue
            }
            if hdr.sequence == lastSeq {
                usleep(8_000)
                continue
            }

            let frameBytes = Int(hdr.stride) * Int(hdr.height)
            let totalBytes = Int(hdr.headerBytes) + frameBytes
            if rawBuf.count < totalBytes {
                rawBuf = [UInt8](repeating: 0, count: totalBytes)
            }

            let got = rawBuf.withUnsafeMutableBytes { ptr -> Int in
                guard let base = ptr.baseAddress else { return -1 }
                return pread(fd, base, totalBytes, 0)
            }
            if got < totalBytes {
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
                isFront: snap.isFront,
                evBias: snap.evBias,
                rgbaOut: &rgbaBuf
            )

            // Apply smooth closed-loop AE or Pro manual ISO/shutter every 4 frames
            if framesInMode % 4 == 1 {
                if let manualISO = snap.manualISO {
                    let g = max(0, min(15, (manualISO / 100) - 1))
                    Self.writeSysctlInt("kern.hakios.cam_gain", value: Int32(g))
                } else if let manualExpUs = snap.manualShutterUs {
                    let lines = max(16, min(3600, manualExpUs / 25))
                    Self.writeSysctlInt("kern.hakios.cam_exposure", value: Int32(lines))
                } else {
                    isp.stepAutoExposure(meanLuma: res.meanLuma, evBias: snap.evBias)
                }
            }

            if let cg = Self.makeCGImage(rgba: rgbaBuf, width: res.outWidth, height: res.outHeight) {
                let fpsStr = "\(hdr.width)×\(hdr.height) RAW10 • #\(hdr.sequence)"
                Task { @MainActor [weak self] in
                    guard let self, self.isStreaming else { return }
                    self.surfaceModel.currentFrame = cg
                    self.surfaceModel.statusLine = fpsStr
                }
            }
        }
    }

    // MARK: - Helpers (sysctl, torch, CGImage, JPEG save)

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

    private static func saveJPEG(_ img: CGImage) -> URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("MiuiCam", isDirectory: true)
            ?? URL(fileURLWithPath: "/private/var/tmp/MiuiCam", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let ts = Int(Date().timeIntervalSince1970)
        let url = dir.appendingPathComponent("IMG_\(ts).jpg")
        if let data = UIImage(cgImage: img).jpegData(compressionQuality: 0.92) {
            try? data.write(to: url, options: .atomic)
        }
        return url
    }
}

// MARK: - Thread-safe stream control state

private final class StreamWorkerState: @unchecked Sendable {
    struct Snapshot {
        let running: Bool
        let mode: Int32
        let isFront: Bool
        let evBias: Double
        let manualISO: Int?
        let manualShutterUs: Int?
    }

    private let lock = NSLock()
    private var running: Bool = false
    private var mode: Int32 = 4
    private var isFront: Bool = false
    private var evBias: Double = 0.0
    private var manualISO: Int? = nil
    private var manualShutterUs: Int? = nil

    func setRunning(_ r: Bool, mode m: Int32, isFront f: Bool) {
        lock.lock()
        running = r
        mode = m
        isFront = f
        lock.unlock()
    }

    func setMode(_ m: Int32, isFront f: Bool) {
        lock.lock()
        mode = m
        isFront = f
        lock.unlock()
    }

    func setPro(_ p: ProCameraParameters) {
        lock.lock()
        evBias = p.exposureBiasEV
        manualISO = p.iso
        manualShutterUs = p.shutterSeconds.map { max(100, Int(($0 * 1_000_000.0).rounded())) }
        lock.unlock()
    }

    func triggerAEReset() {
        lock.lock()
        manualISO = nil
        manualShutterUs = nil
        lock.unlock()
    }

    func snapshot() -> Snapshot {
        lock.lock()
        let s = Snapshot(
            running: running,
            mode: mode,
            isFront: isFront,
            evBias: evBias,
            manualISO: manualISO,
            manualShutterUs: manualShutterUs
        )
        lock.unlock()
        return s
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

// MARK: - Fast Fixed-Point MTK-LSB-10 Half-Res Bayer Demosaic + AWB + AE

private final class FastBayerISP {
    struct Output {
        let outWidth: Int
        let outHeight: Int
        let meanLuma: Double
    }

    // 10-bit (0..1023) -> 8-bit sRGB gamma lookup table
    private let gammaLUT: [UInt8]
    private var emaRGain: Double = 1.45
    private var emaBGain: Double = 1.75
    private var curExposure: Int32 = 800
    private var curGain: Int32 = 3

    init() {
        var lut = [UInt8](repeating: 0, count: 1024)
        for i in 0..<1024 {
            let lin = Double(i) / 1023.0
            let g = pow(lin, 1.0 / 2.2)
            lut[i] = UInt8(min(255, max(0, Int((g * 255.0).rounded()))))
        }
        self.gammaLUT = lut
    }

    func reset() {
        emaRGain = 1.45
        emaBGain = 1.75
        curExposure = 800
        curGain = 3
    }

    func stepAutoExposure(meanLuma: Double, evBias: Double) {
        let target = 210.0 * pow(2.0, max(-2.0, min(2.0, evBias)))
        let luma = max(4.0, meanLuma)
        let ratio = target / luma
        if ratio > 0.85 && ratio < 1.18 {
            return
        }
        // Damped update to avoid oscillation
        let step = 1.0 + (ratio - 1.0) * 0.45
        var total = Double(curExposure) * Double(curGain + 1) * step
        total = max(64.0, min(1500.0 * 16.0, total))

        if total <= 1200.0 {
            curGain = 0
            curExposure = Int32(max(32, min(1200, Int(total))))
        } else {
            let g = min(15, max(1, Int(total / 1200.0)))
            curGain = Int32(g)
            curExposure = Int32(max(200, min(1400, Int(total / Double(g + 1)))))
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
        isFront: Bool,
        evBias: Double,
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

        let groupsPerRow = width >> 2 // 4 pixels per 5 bytes
        let blc = 64
        let evScale = pow(2.0, max(-1.5, min(1.5, evBias)))
        let rMul = Int((emaRGain * evScale * 256.0).rounded())
        let gMul = Int((1.0 * evScale * 256.0).rounded())
        let bMul = Int((emaBGain * evScale * 256.0).rounded())

        var sumR: Int64 = 0
        var sumG: Int64 = 0
        var sumB: Int64 = 0
        var sampleCnt: Int64 = 0

        raw.withUnsafeBufferPointer { srcBuf in
            rgbaOut.withUnsafeMutableBufferPointer { dstBuf in
                gammaLUT.withUnsafeBufferPointer { lut in
                    guard let src = srcBuf.baseAddress,
                          let dst = dstBuf.baseAddress,
                          let gLut = lut.baseAddress else { return }

                    for hy in 0..<hh {
                        let row0 = src.advanced(by: headerBytes + (hy * 2) * stride)
                        let row1 = src.advanced(by: headerBytes + (hy * 2 + 1) * stride)
                        // Portrait destination column for landscape row hy
                        // Rear 90° CW: (lx, ly) -> (dx = hh - 1 - ly, dy = lx)
                        // Front 270° + mirror: (lx, ly) -> (dx = hh - 1 - ly, dy = hw - 1 - lx)
                        let dx = hh - 1 - hy

                        for gx in 0..<groupsPerRow {
                            let off = gx * 5
                            let a0 = Int(row0[off]), a1 = Int(row0[off + 1]), a2 = Int(row0[off + 2]),
                                a3 = Int(row0[off + 3]), a4 = Int(row0[off + 4])
                            let c0 = Int(row1[off]), c1 = Int(row1[off + 1]), c2 = Int(row1[off + 2]),
                                c3 = Int(row1[off + 3]), c4 = Int(row1[off + 4])

                            // Unpack 4 pixels on even row (r0) and 4 pixels on odd row (r1) — MTK-LSB-10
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
                                case 2: // GBRG
                                    rRaw = q10; gRaw = (q00 + q11) >> 1; bRaw = q01
                                default: // 3 = BGGR
                                    rRaw = q11; gRaw = (q01 + q10) >> 1; bRaw = q00
                                }

                                if (hy & 7) == 0 && (gx & 7) == 0 && sub == 0 {
                                    sumR += Int64(rRaw)
                                    sumG += Int64(gRaw)
                                    sumB += Int64(bRaw)
                                    sampleCnt += 1
                                }

                                let rIdx = min(1023, (rRaw * rMul) >> 8)
                                let gIdx = min(1023, (gRaw * gMul) >> 8)
                                let bIdx = min(1023, (bRaw * bMul) >> 8)

                                let lx = (gx << 1) + sub
                                let dy = isFront ? (hw - 1 - lx) : lx
                                let dstOff = (dy * outW + dx) * 4
                                dst[dstOff]     = gLut[rIdx]
                                dst[dstOff + 1] = gLut[gIdx]
                                dst[dstOff + 2] = gLut[bIdx]
                                dst[dstOff + 3] = 255
                            }
                        }
                    }
                }
            }
        }

        let cnt = Double(max(1, sampleCnt))
        let mr = Double(sumR) / cnt
        let mg = Double(sumG) / cnt
        let mb = Double(sumB) / cnt

        if mg > 8.0 && mr > 4.0 && mb > 4.0 {
            let newR = min(2.6, max(0.75, mg / mr))
            let newB = min(2.8, max(0.75, mg / mb))
            emaRGain = emaRGain * 0.8 + newR * 0.2
            emaBGain = emaBGain * 0.8 + newB * 0.2
        }

        return Output(outWidth: outW, outHeight: outH, meanLuma: mg)
    }
}

private struct MtkHALPreviewView: View {
    @ObservedObject var model: MtkPreviewSurfaceModel

    var body: some View {
        ZStack {
            CamTheme.canvasBlack
            if let cg = model.currentFrame {
                Image(decorative: cg, scale: 1.0)
                    .resizable()
                    .scaledToFill()
                    .scaleEffect(model.zoomScale)
                    .clipped()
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
