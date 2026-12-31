import SwiftUI

/// Entry point for MiuiCam-Swift on HakiOS (iOS 16.5 / tanzanite).
/// Selects the best available backend in priority order:
///   1. `MtkCameraHALBridge` (when `/dev/mtkcam0` or `mtkcamd.sock` is active on HakiOS)
///   2. `AVFoundationBackend` (when Apple capture devices are present)
///   3. `MockCameraBackend` (guaranteed crash-free fallback while kernel ISP is under bring-up)
@main
public struct MiuiCamApp: App {
    @StateObject private var cameraState: CameraState

    public init() {
        let selectedBackend = Self.resolveDefaultBackend()
        _cameraState = StateObject(wrappedValue: CameraState(backend: selectedBackend))
    }

    public var body: some Scene {
        WindowGroup {
            CameraRootView(state: cameraState)
        }
    }

    @MainActor
    private static func resolveDefaultBackend() -> CameraBackendProtocol {
        let mtk = MtkCameraHALBridge()
        if mtk.isAvailable {
            return mtk
        }
        #if canImport(AVFoundation)
        let av = AVFoundationBackend()
        if av.isAvailable {
            return av
        }
        #endif
        return MockCameraBackend()
    }
}
