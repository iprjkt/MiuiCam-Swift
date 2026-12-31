import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Observable state backing the lightweight mock viewfinder preview.
@MainActor
final class MockPreviewModel: ObservableObject {
    @Published var mode: CameraMode = .photo
    @Published var position: CameraPosition = .rear
    @Published var lens: CameraLensOption = .wide
    @Published var zoomFactor: CGFloat = 1.0
    @Published var flashMode: CameraFlashMode = .off
    @Published var hdrMode: CameraHDRMode = .auto
    @Published var proParams: ProCameraParameters = ProCameraParameters()
    @Published var isRunning: Bool = false
    @Published var isRecording: Bool = false
    @Published var lastFocusPoint: CGPoint? = nil
}

/// Default camera backend on HakiOS while the MT6789 SENINF/CAMSV XNU driver is under bring-up.
/// Keeps Mali-G57 MC2 load minimal (flat vector/gradient preview, zero Metal shaders or stacked blurs).
@MainActor
public final class MockCameraBackend: CameraBackendProtocol {
    public let capabilities: CameraBackendCapabilities = .tanzaniteDefault
    public var isAvailable: Bool { true }

    private let model = MockPreviewModel()
    private var captureCounter: Int = 0

    public init() {}

    public var previewView: AnyView {
        AnyView(MockViewfinderCanvas(model: model))
    }

    public func startSession() async {
        model.isRunning = true
    }

    public func stopSession() {
        model.isRunning = false
        model.isRecording = false
    }

    public func configure(
        mode: CameraMode,
        position: CameraPosition,
        lens: CameraLensOption,
        aspectRatio: CameraAspectRatio,
        videoQuality: VideoQualityPreset
    ) {
        model.mode = mode
        model.position = position
        model.lens = lens
    }

    public func setZoom(_ factor: CGFloat) {
        model.zoomFactor = factor
    }

    public func setFlashMode(_ mode: CameraFlashMode) {
        model.flashMode = mode
    }

    public func setHDRMode(_ mode: CameraHDRMode) {
        model.hdrMode = mode
    }

    public func setProParameters(_ params: ProCameraParameters) {
        model.proParams = params
    }

    public func focus(at normalizedPoint: CGPoint) {
        model.lastFocusPoint = normalizedPoint
    }

    public func capturePhoto(
        mode: CameraMode,
        aspectRatio: CameraAspectRatio,
        pro: ProCameraParameters
    ) async -> CapturedMediaItem? {
        captureCounter += 1
        let image = renderSimulatedFrame(
            index: captureCounter,
            mode: mode,
            aspectRatio: aspectRatio,
            pro: pro
        )
        let savedURL = persistJPEGIfPossible(image: image, index: captureCounter)
        let isoText = pro.iso.map { "ISO \($0)" } ?? "Auto ISO"
        let shutterText = ProCameraParameters.formatShutter(pro.shutterSeconds)
        let summary = "\(mode.rawValue) • \(String(format: "%.1fx", model.zoomFactor)) • \(isoText) • \(shutterText)"
        return CapturedMediaItem(
            mode: mode,
            fileURL: savedURL,
            summary: summary,
            thumbnailImage: image
        )
    }

    public func startVideoRecording(quality: VideoQualityPreset) {
        model.isRecording = true
    }

    public func stopVideoRecording() async -> CapturedMediaItem? {
        model.isRecording = false
        captureCounter += 1
        let thumb = renderSimulatedFrame(
            index: captureCounter,
            mode: .video,
            aspectRatio: .sixteenByNine,
            pro: model.proParams
        )
        return CapturedMediaItem(
            mode: .video,
            fileURL: nil,
            summary: "Video Clip • \(String(format: "%.1fx", model.zoomFactor)) (Mock)",
            thumbnailImage: thumb
        )
    }

    // MARK: - Lightweight CPU-rendered synthetic capture (zero GPU overhead)

    private func renderSimulatedFrame(
        index: Int,
        mode: CameraMode,
        aspectRatio: CameraAspectRatio,
        pro: ProCameraParameters
    ) -> CGImage? {
        let width = 360
        let height: Int
        switch aspectRatio {
        case .square: height = 360
        case .sixteenByNine: height = 640
        case .full: height = 720
        case .fourByThree: height = 480
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        // Map EV & WB to subtle studio gradient tones so Pro adjustments are visible in saved thumbs.
        let evShift = max(-0.35, min(0.35, pro.exposureBiasEV * 0.08))
        let kelvin = Double(pro.whiteBalanceKelvin ?? 5200)
        let warmBias = max(-0.12, min(0.12, (kelvin - 5200.0) / 24000.0))

        let topR = CGFloat(max(0.04, min(0.95, 0.14 + evShift + warmBias)))
        let topG = CGFloat(max(0.04, min(0.95, 0.17 + evShift)))
        let topB = CGFloat(max(0.04, min(0.95, 0.24 + evShift - warmBias)))

        let botR = CGFloat(max(0.02, min(0.90, 0.07 + evShift + warmBias)))
        let botG = CGFloat(max(0.02, min(0.90, 0.09 + evShift)))
        let botB = CGFloat(max(0.02, min(0.90, 0.12 + evShift - warmBias)))

        let colors = [
            CGColor(colorSpace: colorSpace, components: [topR, topG, topB, 1.0])!,
            CGColor(colorSpace: colorSpace, components: [botR, botG, botB, 1.0])!
        ] as CFArray
        if let grad = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: 0, y: CGFloat(height)),
                end: CGPoint(x: CGFloat(width), y: 0),
                options: []
            )
        }

        // Draw crisp optical calibration target circle scaled by current zoomFactor.
        let radius = min(CGFloat(width), CGFloat(height)) * 0.18 * min(model.zoomFactor, 3.0)
        let center = CGPoint(x: CGFloat(width) * 0.5, y: CGFloat(height) * 0.5)
        ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [1.0, 0.808, 0.086, 0.75])!)
        ctx.setLineWidth(2.0)
        ctx.strokeEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))

        // Subtle horizontal framing ticks.
        ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [1.0, 1.0, 1.0, 0.22])!)
        ctx.setLineWidth(1.0)
        ctx.move(to: CGPoint(x: center.x - 24, y: center.y))
        ctx.addLine(to: CGPoint(x: center.x + 24, y: center.y))
        ctx.move(to: CGPoint(x: center.x, y: center.y - 24))
        ctx.addLine(to: CGPoint(x: center.x, y: center.y + 24))
        ctx.strokePath()

        _ = (index, mode)
        return ctx.makeImage()
    }

    private func persistJPEGIfPossible(image: CGImage?, index: Int) -> URL? {
        guard let image else { return nil }
        let fm = FileManager.default
        let candidateDirs: [URL] = [
            URL(fileURLWithPath: "/private/var/mobile/Media/DCIM/100MIUICAM", isDirectory: true),
            fm.urls(for: .documentDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory
        ]
        for dir in candidateDirs {
            do {
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                let filename = String(format: "MIUICAM_MOCK_%04d.jpg", index)
                let url = dir.appendingPathComponent(filename)
                guard let dest = CGImageDestinationCreateWithURL(
                    url as CFURL,
                    UTType.jpeg.identifier as CFString,
                    1,
                    nil
                ) else { continue }
                let opts: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.88]
                CGImageDestinationAddImage(dest, image, opts as CFDictionary)
                if CGImageDestinationFinalize(dest) {
                    return url
                }
            } catch {
                continue
            }
        }
        return nil
    }
}

/// Lightweight studio viewfinder canvas that reacts smoothly to zoom, lens, EV, and WB changes.
private struct MockViewfinderCanvas: View {
    @ObservedObject var model: MockPreviewModel

    private var evBrightness: Double {
        max(-0.22, min(0.24, model.proParams.exposureBiasEV * 0.055))
    }

    private var tintOverlay: Color {
        guard let k = model.proParams.whiteBalanceKelvin else { return .clear }
        if k > 5400 {
            return Color.orange.opacity(min(0.18, Double(k - 5400) / 14000.0))
        } else if k < 5000 {
            return Color.blue.opacity(min(0.18, Double(5000 - k) / 14000.0))
        }
        return .clear
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                LinearGradient(
                    colors: model.position == .front
                        ? [Color(red: 0.13, green: 0.15, blue: 0.21), Color(red: 0.06, green: 0.07, blue: 0.10)]
                        : [Color(red: 0.10, green: 0.12, blue: 0.16), Color(red: 0.04, green: 0.05, blue: 0.07)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                // Optical scale reference rings that scale smoothly with zoomFactor
                let baseSize = min(geo.size.width, geo.size.height) * 0.42
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                        .frame(width: baseSize, height: baseSize)
                    Circle()
                        .stroke(CamTheme.accentYellow.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [4, 6]))
                        .frame(width: baseSize * 0.62, height: baseSize * 0.62)

                    Rectangle()
                        .fill(Color.white.opacity(0.16))
                        .frame(width: 24, height: 1)
                    Rectangle()
                        .fill(Color.white.opacity(0.16))
                        .frame(width: 1, height: 24)
                }
                .scaleEffect(min(model.zoomFactor, 4.0))
                .animation(CamTheme.quickAnimation, value: model.zoomFactor)

                // Live telemetry watermark badge (non-proprietary, clean bring-up diagnostics)
                VStack(spacing: 4) {
                    Text(model.position == .front ? "OV20B40 FRONT 20MP" : (model.lens == .macro ? "SC202V MACRO 2MP" : "S5KHM6 MAIN 108MP"))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundColor(CamTheme.textSecondary)
                    Text("MT6789 MOCK ISP • \(model.mode.rawValue.uppercased()) • \(String(format: "%.1fx", model.zoomFactor))")
                        .font(.system(size: 10, weight: .regular, design: .monospaced))
                        .foregroundColor(CamTheme.textMuted)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(CamTheme.capsuleDark)
                .cornerRadius(8)
                .offset(y: geo.size.height * 0.19)

                tintOverlay
            }
            .brightness(evBrightness)
            .clipped()
        }
    }
}
