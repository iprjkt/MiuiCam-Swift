import CoreGraphics
import Foundation
import SwiftUI

/// Describes the active camera hardware or simulation backend.
public enum CameraBackendKind: String, Equatable {
    case mock = "MOCK ISP"
    case mtkHAL = "MT6789 HAL"
    case avFoundation = "AVFoundation"
}

/// Logical camera lens position.
public enum CameraPosition: String, CaseIterable, Equatable {
    case rear
    case front
}

/// Lens selection for multi-sensor rear arrays (tanzanite: wide + macro + depth).
public enum CameraLensOption: String, CaseIterable, Identifiable, Equatable {
    case wide = "W"
    case macro = "M"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .wide: return "Wide 108MP"
        case .macro: return "Macro 2MP"
        }
    }
}

/// Primary capture modes matching HyperOS/MIUI Camera layout order.
public enum CameraMode: String, CaseIterable, Identifiable, Equatable {
    case pro = "Pro"
    case video = "Video"
    case photo = "Photo"
    case portrait = "Portrait"
    case night = "Night"
    case ultraHD = "108MP"
    case panorama = "Panorama"
    case documents = "Documents"

    public var id: String { rawValue }

    public var isVideoMode: Bool { self == .video }

    public var supportsProControls: Bool { self == .pro }

    public var supportsHDR: Bool {
        switch self {
        case .photo, .portrait, .pro: return true
        default: return false
        }
    }

    public var defaultAspectRatio: CameraAspectRatio {
        switch self {
        case .video, .panorama: return .sixteenByNine
        default: return .fourByThree
        }
    }

    /// Extracted HyperOS vector PDF asset name for More Modes grid (`ic_mode_*`).
    public var iconAssetName: String {
        switch self {
        case .pro: return "cam_mode_pro"
        case .video: return "cam_mode_video"
        case .photo: return "cam_mode_photo"
        case .portrait: return "cam_mode_portrait"
        case .night: return "cam_mode_night"
        case .ultraHD: return "cam_mode_108mp"
        case .panorama: return "cam_mode_pano"
        case .documents: return "cam_mode_doc"
        }
    }
}

public enum CameraFlashMode: String, CaseIterable, Equatable {
    case off
    case auto
    case on
    case torch

    /// Extracted HyperOS top-bar vector PDF asset name (`ic_new_config_flash_*_top_mm.xml`).
    public var iconAssetName: String {
        switch self {
        case .off: return "cam_flash_off"
        case .auto: return "cam_flash_auto"
        case .on: return "cam_flash_on"
        case .torch: return "cam_flash_torch"
        }
    }

    public var label: String {
        switch self {
        case .off: return "Off"
        case .auto: return "Auto"
        case .on: return "On"
        case .torch: return "Torch"
        }
    }

    public var isActive: Bool { self != .off }

    public func next(forVideo: Bool) -> CameraFlashMode {
        if forVideo {
            return self == .torch ? .off : .torch
        }
        switch self {
        case .off: return .auto
        case .auto: return .on
        case .on: return .torch
        case .torch: return .off
        }
    }
}

public enum CameraHDRMode: String, CaseIterable, Equatable {
    case off = "OFF"
    case auto = "AUTO"
    case on = "ON"

    public var next: CameraHDRMode {
        switch self {
        case .off: return .auto
        case .auto: return .on
        case .on: return .off
        }
    }

    public var isActive: Bool { self != .off }

    /// Extracted HyperOS top-bar HDR vector PDF asset name.
    public var iconAssetName: String {
        switch self {
        case .off: return "cam_hdr_off"
        case .auto: return "cam_hdr_auto"
        case .on: return "cam_hdr_on"
        }
    }
}

public enum CameraAspectRatio: String, CaseIterable, Equatable {
    case fourByThree = "4:3"
    case sixteenByNine = "16:9"
    case square = "1:1"
    case full = "Full"

    public var next: CameraAspectRatio {
        switch self {
        case .fourByThree: return .sixteenByNine
        case .sixteenByNine: return .square
        case .square: return .full
        case .full: return .fourByThree
        }
    }

    /// Portrait-oriented height / width ratio (nil means fill available frame).
    public var portraitHeightToWidth: CGFloat? {
        switch self {
        case .fourByThree: return 4.0 / 3.0
        case .sixteenByNine: return 16.0 / 9.0
        case .square: return 1.0
        case .full: return nil
        }
    }
}

public enum CameraTimerDuration: Int, CaseIterable, Equatable {
    case off = 0
    case three = 3
    case five = 5
    case ten = 10

    public var label: String {
        self == .off ? "Off" : "\(rawValue)s"
    }

    /// Extracted HyperOS top-bar timer vector PDF asset name (`ic_top_config_timer_*.xml`).
    public var iconAssetName: String {
        switch self {
        case .off: return "cam_timer_off"
        case .three: return "cam_timer_3s"
        case .five: return "cam_timer_5s"
        case .ten: return "cam_timer_10s"
        }
    }

    public var next: CameraTimerDuration {
        switch self {
        case .off: return .three
        case .three: return .five
        case .five: return .ten
        case .ten: return .off
        }
    }
}

public enum VideoQualityPreset: String, CaseIterable, Equatable {
    case hd720p30 = "720p 30"
    case fhd1080p30 = "1080p 30"
    case fhd1080p60 = "1080p 60"

    public var next: VideoQualityPreset {
        switch self {
        case .hd720p30: return .fhd1080p30
        case .fhd1080p30: return .fhd1080p60
        case .fhd1080p60: return .hd720p30
        }
    }
}

/// Manual ISP parameters exposed in Pro Mode.
public struct ProCameraParameters: Equatable {
    /// White balance in Kelvin (`nil` = Auto). Range: 2400...8000 K.
    public var whiteBalanceKelvin: Int?
    /// Manual focus normalized position (`nil` = Auto AF). `0.0` macro .. `1.0` infinity.
    public var focusPosition: Double?
    /// Shutter exposure duration in seconds (`nil` = Auto AE).
    public var shutterSeconds: Double?
    /// ISO sensitivity (`nil` = Auto ISO). Range: 50...6400.
    public var iso: Int?
    /// Exposure compensation in EV steps (`-4.0 ... +4.0`).
    public var exposureBiasEV: Double
    /// Request unprocessed RAW10 / DNG alongside JPEG when supported by backend.
    public var rawCaptureEnabled: Bool

    public init(
        whiteBalanceKelvin: Int? = nil,
        focusPosition: Double? = nil,
        shutterSeconds: Double? = nil,
        iso: Int? = nil,
        exposureBiasEV: Double = 0.0,
        rawCaptureEnabled: Bool = false
    ) {
        self.whiteBalanceKelvin = whiteBalanceKelvin
        self.focusPosition = focusPosition
        self.shutterSeconds = shutterSeconds
        self.iso = iso
        self.exposureBiasEV = exposureBiasEV
        self.rawCaptureEnabled = rawCaptureEnabled
    }

    public static let isoStops: [Int] = [50, 100, 160, 200, 320, 400, 640, 800, 1250, 1600, 3200, 6400]

    public static let shutterStops: [Double] = [
        1.0 / 4000.0, 1.0 / 2000.0, 1.0 / 1000.0, 1.0 / 500.0, 1.0 / 250.0,
        1.0 / 125.0, 1.0 / 60.0, 1.0 / 30.0, 1.0 / 15.0, 1.0 / 8.0,
        1.0 / 4.0, 0.5, 1.0, 2.0, 4.0, 8.0, 15.0, 30.0
    ]

    public static let wbStops: [Int] = Array(stride(from: 2400, through: 8000, by: 200))

    public static func formatShutter(_ seconds: Double?) -> String {
        guard let seconds else { return "Auto" }
        if seconds >= 0.99 {
            return String(format: "%.0fs", seconds)
        }
        let denom = max(1, Int((1.0 / seconds).rounded()))
        return "1/\(denom)"
    }
}

/// Snapshot of a captured frame or still photo for the gallery thumbnail & review sheet.
public struct CapturedMediaItem: Identifiable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let mode: CameraMode
    public let fileURL: URL?
    public let summary: String
    public let thumbnailImage: CGImage?

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        mode: CameraMode,
        fileURL: URL? = nil,
        summary: String,
        thumbnailImage: CGImage? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.mode = mode
        self.fileURL = fileURL
        self.summary = summary
        self.thumbnailImage = thumbnailImage
    }

    public static func == (lhs: CapturedMediaItem, rhs: CapturedMediaItem) -> Bool {
        lhs.id == rhs.id && lhs.timestamp == rhs.timestamp && lhs.fileURL == rhs.fileURL
    }
}

/// Hardware-reported backend capabilities.
public struct CameraBackendCapabilities: Equatable {
    public let kind: CameraBackendKind
    public let zoomPresets: [CGFloat]
    public let minZoom: CGFloat
    public let maxZoom: CGFloat
    public let supportsRaw10: Bool
    public let supportsMacroLens: Bool
    public let sensorDescription: String
    public let diagnosticsEndpoint: String

    public init(
        kind: CameraBackendKind,
        zoomPresets: [CGFloat],
        minZoom: CGFloat,
        maxZoom: CGFloat,
        supportsRaw10: Bool,
        supportsMacroLens: Bool,
        sensorDescription: String,
        diagnosticsEndpoint: String = "in-memory"
    ) {
        self.kind = kind
        self.zoomPresets = zoomPresets
        self.minZoom = minZoom
        self.maxZoom = maxZoom
        self.supportsRaw10 = supportsRaw10
        self.supportsMacroLens = supportsMacroLens
        self.sensorDescription = sensorDescription
        self.diagnosticsEndpoint = diagnosticsEndpoint
    }

    /// Default tanzanite (Redmi Note 14 4G) lens profile: S5KHM6 108MP main + SC202V macro.
    public static let tanzaniteDefault = CameraBackendCapabilities(
        kind: .mock,
        zoomPresets: [1.0, 2.0, 3.0],
        minZoom: 1.0,
        maxZoom: 10.0,
        supportsRaw10: true,
        supportsMacroLens: true,
        sensorDescription: "S5KHM6 108MP (Mock ISP)",
        diagnosticsEndpoint: "mock://tanzanite-isp"
    )
}

/// Hardware-agnostic camera backend interface.
/// `Sources/UI/` never talks to hardware directly; it goes through `CameraState` -> `CameraBackendProtocol`.
@MainActor
public protocol CameraBackendProtocol: AnyObject {
    var capabilities: CameraBackendCapabilities { get }
    var isAvailable: Bool { get }
    var previewView: AnyView { get }

    func startSession() async
    func stopSession()
    func configure(
        mode: CameraMode,
        position: CameraPosition,
        lens: CameraLensOption,
        aspectRatio: CameraAspectRatio,
        videoQuality: VideoQualityPreset
    )
    func setZoom(_ factor: CGFloat)
    func setFlashMode(_ mode: CameraFlashMode)
    func setHDRMode(_ mode: CameraHDRMode)
    func setProParameters(_ params: ProCameraParameters)
    func focus(at normalizedPoint: CGPoint)
    func capturePhoto(
        mode: CameraMode,
        aspectRatio: CameraAspectRatio,
        pro: ProCameraParameters
    ) async -> CapturedMediaItem?
    func startVideoRecording(quality: VideoQualityPreset)
    func stopVideoRecording() async -> CapturedMediaItem?
}
