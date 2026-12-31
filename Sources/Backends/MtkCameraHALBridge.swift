import CoreGraphics
import Darwin
import Foundation
import SwiftUI

/// Wire contract between `MiuiCam-Swift` and the future `mtkcamd` userspace ISP daemon
/// (backed by `/dev/mtkcam0` SENINF + CAMSV2 kernel driver on MT6789 / HakiOS).
///
/// See `docs/CAMERA_HAL_PORTING.md` for full hardware register, I2C, and DMA details.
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
}

/// Clean-room bridge from `MiuiCam-Swift` to XNU `/dev/mtkcam0` and userspace `mtkcamd` IPC.
/// Reports `isAvailable == false` cleanly until the kernel node or daemon socket exists,
/// allowing `MiuiCamApp` to fall back to `MockCameraBackend` without crashing.
@MainActor
public final class MtkCameraHALBridge: CameraBackendProtocol {
    public static let deviceNodePath = "/dev/mtkcam0"
    public static let daemonSocketPath = "/private/var/run/mtkcamd.sock"
    public static let previewShmPath = "/private/var/tmp/mtkcam_preview.shm"

    public let capabilities = CameraBackendCapabilities(
        kind: .mtkHAL,
        zoomPresets: [1.0, 2.0, 3.0],
        minZoom: 1.0,
        maxZoom: 10.0,
        supportsRaw10: true,
        supportsMacroLens: true,
        sensorDescription: "MT6789 SENINF/CAMSV2 (S5KHM6 + OV20B40 + SC202V)",
        diagnosticsEndpoint: "/private/var/run/mtkcamd.sock"
    )

    public var isAvailable: Bool {
        access(Self.daemonSocketPath, F_OK) == 0 || access(Self.deviceNodePath, F_OK) == 0
    }

    private let surfaceModel = MtkPreviewSurfaceModel()
    private var activeSlot: Int = 0 // 0=cam0 S5KHM6, 1=cam1 OV20B40, 2=cam2 OV02F1B, 3=cam3 SC202V
    private var lastZoom: CGFloat = 1.0
    private var lastFlash: CameraFlashMode = .off
    private var lastPro: ProCameraParameters = ProCameraParameters()

    public init() {}

    public var previewView: AnyView {
        AnyView(MtkHALPreviewView(model: surfaceModel))
    }

    public func startSession() async {
        guard isAvailable else {
            surfaceModel.daemonConnected = false
            return
        }
        surfaceModel.daemonConnected = sendControl(command: "start")
    }

    public func stopSession() {
        if surfaceModel.daemonConnected {
            _ = sendControl(command: "stop")
        }
        surfaceModel.daemonConnected = false
        surfaceModel.currentFrame = nil
    }

    public func configure(
        mode: CameraMode,
        position: CameraPosition,
        lens: CameraLensOption,
        aspectRatio: CameraAspectRatio,
        videoQuality: VideoQualityPreset
    ) {
        if position == .front {
            activeSlot = 1
            surfaceModel.activeSensorName = "OV20B40 (cam1)"
        } else if lens == .macro {
            activeSlot = 3
            surfaceModel.activeSensorName = "SC202V (cam3)"
        } else {
            activeSlot = 0
            surfaceModel.activeSensorName = "S5KHM6 (cam0)"
        }
        _ = (mode, aspectRatio, videoQuality)
        _ = sendControl(command: "configure")
    }

    public func setZoom(_ factor: CGFloat) {
        lastZoom = factor
        _ = sendControl(command: "set_zoom")
    }

    public func setFlashMode(_ mode: CameraFlashMode) {
        lastFlash = mode
        _ = sendControl(command: "set_flash")
    }

    public func setHDRMode(_ mode: CameraHDRMode) {
        _ = mode
    }

    public func setProParameters(_ params: ProCameraParameters) {
        lastPro = params
        _ = sendControl(command: "set_pro")
    }

    public func focus(at normalizedPoint: CGPoint) {
        _ = normalizedPoint
        _ = sendControl(command: "af_trigger")
    }

    public func capturePhoto(
        mode: CameraMode,
        aspectRatio: CameraAspectRatio,
        pro: ProCameraParameters
    ) async -> CapturedMediaItem? {
        lastPro = pro
        guard sendControl(command: "capture_still") else { return nil }
        return CapturedMediaItem(
            mode: mode,
            fileURL: URL(fileURLWithPath: "/private/var/mobile/Media/DCIM/100APPLE"),
            summary: "\(surfaceModel.activeSensorName) • \(mode.rawValue)",
            thumbnailImage: surfaceModel.currentFrame
        )
    }

    public func startVideoRecording(quality: VideoQualityPreset) {
        _ = quality
        _ = sendControl(command: "video_start")
    }

    public func stopVideoRecording() async -> CapturedMediaItem? {
        guard sendControl(command: "video_stop") else { return nil }
        return CapturedMediaItem(
            mode: .video,
            fileURL: URL(fileURLWithPath: "/private/var/mobile/Media/DCIM/100APPLE"),
            summary: "\(surfaceModel.activeSensorName) • Video",
            thumbnailImage: surfaceModel.currentFrame
        )
    }

    // MARK: - Unix Domain Socket IPC to mtkcamd

    @discardableResult
    private func sendControl(command: String) -> Bool {
        guard access(Self.daemonSocketPath, F_OK) == 0 else { return false }

        let shutterUs = lastPro.shutterSeconds.map { max(1, Int(($0 * 1_000_000.0).rounded())) }
        let focusDac = lastPro.focusPosition.map { Int((min(max($0, 0.0), 1.0) * 1023.0).rounded()) }
        let payload = MtkCamControlPayload(
            command: command,
            sensorSlot: activeSlot,
            zoom: Double(lastZoom),
            flashMode: lastFlash.rawValue,
            iso: lastPro.iso,
            shutterMicroseconds: shutterUs,
            exposureBiasEV: lastPro.exposureBiasEV,
            whiteBalanceKelvin: lastPro.whiteBalanceKelvin,
            focusDacPosition: focusDac,
            raw10: lastPro.rawCaptureEnabled
        )
        guard let json = try? JSONEncoder().encode(payload) else { return false }

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(Self.daemonSocketPath.utf8CString)
        let maxLen = MemoryLayout.size(ofValue: addr.sun_path)
        guard pathBytes.count <= maxLen else { return false }
        withUnsafeMutableBytes(of: &addr.sun_path) { dst in
            for i in 0..<pathBytes.count {
                dst[i] = UInt8(bitPattern: pathBytes[i])
            }
        }

        let addrLen = socklen_t(MemoryLayout<sockaddr_un>.size)
        let rc = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                connect(fd, sa, addrLen)
            }
        }
        guard rc == 0 else { return false }

        return json.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return false }
            return write(fd, base, raw.count) == raw.count
        }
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
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "camera.metering.matrix")
                        .font(.system(size: 28, weight: .light))
                        .foregroundColor(CamTheme.accentYellow)
                    Text(model.activeSensorName)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(CamTheme.textPrimary)
                    Text(model.daemonConnected ? "Streaming CAMSV2 RAW10..." : "Waiting for mtkcamd")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(CamTheme.textMuted)
                }
            }
        }
    }
}
