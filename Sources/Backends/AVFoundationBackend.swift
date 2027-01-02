import CoreGraphics
import Foundation
import SwiftUI

#if canImport(AVFoundation)
import AVFoundation
import UIKit

/// Standard AVFoundation camera backend shim.
/// Automatically usable once HakiOS exposes a working FigCapture / cameracaptured HAL,
/// or when running MiuiCam-Swift on stock iOS 16.5+ devices.
@MainActor
public final class AVFoundationBackend: NSObject, CameraBackendProtocol {
    public let capabilities: CameraBackendCapabilities
    public var isAvailable: Bool {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil
    }

    private let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private var currentDevice: AVCaptureDevice?
    private var pendingPhotoContinuation: CheckedContinuation<CapturedMediaItem?, Never>?
    private var pendingCaptureMode: CameraMode = .photo
    private var isConfigured = false

    public override init() {
        let hasUltraWide = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back) != nil
        self.capabilities = CameraBackendCapabilities(
            kind: .avFoundation,
            zoomPresets: hasUltraWide ? [0.6, 1.0, 2.0, 3.0] : [1.0, 2.0, 3.0],
            minZoom: hasUltraWide ? 0.6 : 1.0,
            maxZoom: 10.0,
            supportsRaw10: false,
            supportsMacroLens: false,
            sensorDescription: "AVFoundation Capture"
        )
        super.init()
    }

    public var previewView: AnyView {
        AnyView(AVPreviewLayerView(session: session))
    }

    public func startSession() async {
        guard isAvailable else { return }
        if !isConfigured {
            configureSession(position: .rear)
        }
        let captureSession = session
        DispatchQueue.global(qos: .userInitiated).async {
            if !captureSession.isRunning {
                captureSession.startRunning()
            }
        }
    }

    public func stopSession() {
        let captureSession = session
        DispatchQueue.global(qos: .userInitiated).async {
            if captureSession.isRunning {
                captureSession.stopRunning()
            }
        }
    }

    public func configure(
        mode: CameraMode,
        position: CameraPosition,
        lens: CameraLensOption,
        aspectRatio: CameraAspectRatio,
        videoQuality: VideoQualityPreset
    ) {
        guard isAvailable else { return }
        configureSession(position: position)
    }

    public func setZoom(_ factor: CGFloat) {
        guard let device = currentDevice else { return }
        let minZ = max(1.0, device.minAvailableVideoZoomFactor)
        let hwMax = max(minZ, min(device.activeFormat.videoMaxZoomFactor, device.maxAvailableVideoZoomFactor))
        let clamped = min(max(factor, minZ), hwMax)
        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = clamped
            device.unlockForConfiguration()
        } catch {}
    }

    public func setFlashMode(_ mode: CameraFlashMode) {
        guard let device = currentDevice, device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            device.torchMode = (mode == .torch) ? .on : .off
            device.unlockForConfiguration()
        } catch {}
    }

    public func setHDRMode(_ mode: CameraHDRMode) {
        _ = mode
    }

    public func setProParameters(_ params: ProCameraParameters) {
        guard let device = currentDevice else { return }
        do {
            try device.lockForConfiguration()
            if let iso = params.iso, let shutter = params.shutterSeconds {
                let minISO = device.activeFormat.minISO
                let maxISO = device.activeFormat.maxISO
                let clampedISO = min(max(Float(iso), minISO), maxISO)
                let duration = CMTimeMakeWithSeconds(shutter, preferredTimescale: 1_000_000)
                device.setExposureModeCustom(duration: duration, iso: clampedISO, completionHandler: nil)
            } else if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
                let minEV = device.minExposureTargetBias
                let maxEV = device.maxExposureTargetBias
                let ev = min(max(Float(params.exposureBiasEV), minEV), maxEV)
                device.setExposureTargetBias(ev, completionHandler: nil)
            }
            if let focus = params.focusPosition, device.isFocusModeSupported(.locked) {
                device.setFocusModeLocked(lensPosition: Float(min(max(focus, 0.0), 1.0)), completionHandler: nil)
            } else if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            device.unlockForConfiguration()
        } catch {}
    }

    public func focus(at normalizedPoint: CGPoint) {
        guard let device = currentDevice else { return }
        do {
            try device.lockForConfiguration()
            if device.isFocusPointOfInterestSupported {
                device.focusPointOfInterest = normalizedPoint
                if device.isFocusModeSupported(.autoFocus) {
                    device.focusMode = .autoFocus
                }
            }
            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = normalizedPoint
                if device.isExposureModeSupported(.autoExpose) {
                    device.exposureMode = .autoExpose
                }
            }
            device.unlockForConfiguration()
        } catch {}
    }

    public func capturePhoto(
        mode: CameraMode,
        aspectRatio: CameraAspectRatio,
        pro: ProCameraParameters
    ) async -> CapturedMediaItem? {
        guard isAvailable, session.isRunning else { return nil }
        pendingCaptureMode = mode
        return await withCheckedContinuation { cont in
            self.pendingPhotoContinuation = cont
            let settings = AVCapturePhotoSettings()
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    public func startVideoRecording(quality: VideoQualityPreset) {
        _ = quality
    }

    public func stopVideoRecording() async -> CapturedMediaItem? {
        nil
    }

    private func configureSession(position: CameraPosition) {
        let avPos: AVCaptureDevice.Position = (position == .front) ? .front : .back
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: avPos) else {
            return
        }
        session.beginConfiguration()
        session.sessionPreset = .photo
        for input in session.inputs {
            session.removeInput(input)
        }
        if let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
            session.addInput(input)
            currentDevice = device
        }
        if !session.outputs.contains(photoOutput), session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
        }
        session.commitConfiguration()
        isConfigured = true
    }
}

extension AVFoundationBackend: AVCapturePhotoCaptureDelegate {
    nonisolated public func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        let cgImage = photo.cgImageRepresentation()
        Task { @MainActor [weak self] in
            guard let self else { return }
            let item: CapturedMediaItem? = (error == nil) ? CapturedMediaItem(
                mode: self.pendingCaptureMode,
                fileURL: nil,
                summary: "\(self.pendingCaptureMode.rawValue) (AVFoundation)",
                thumbnailImage: cgImage
            ) : nil
            self.pendingPhotoContinuation?.resume(returning: item)
            self.pendingPhotoContinuation = nil
        }
    }
}

private struct AVPreviewLayerView: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewContainerView {
        let v = PreviewContainerView()
        v.previewLayer.session = session
        v.previewLayer.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ uiView: PreviewContainerView, context: Context) {
        uiView.previewLayer.session = session
    }

    final class PreviewContainerView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}
#endif
