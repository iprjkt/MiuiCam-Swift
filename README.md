# MiuiCam-Swift

Clean-room Swift / SwiftUI camera application and MediaTek `MT6789` camera ISP/HAL bring-up roadmap for **HakiOS** (iOS 16.5 / Darwin 22.5.0 / `xnu-8796.121.2`) on **Xiaomi Redmi Note 14 4G (`tanzanite`, `Mali-G57 MC2`)**.

## Current Status

- **UI Scaffold & State Layer:** Complete, targeting **iOS 16.5** (`ObservableObject` / `@Published`, no iOS 17+ APIs) with lightweight flat-scrim rendering tuned for `Mali-G57 MC2` (no stacked blur materials).
- **Active Default Backend:** `MockCameraBackend` provides a responsive studio viewfinder, simulated still/video capture, and JPEG persistence so the app runs cleanly on HakiOS before kernel camera drivers are loaded.
- **Hardware Bring-Up:** Ready for staged XNU kernel `I2C` (`S5KHM6` / `OV20B40` / `OV02F1B` / `SC202V`) + `SENINF` + `CAMSV2` RAW10 DMA bring-up and userspace NEON ISP daemon (`mtkcamd`) over `MtkCameraHALBridge`.

## Repository Layout

```text
MiuiCam-Swift/
├── .gitignore
├── README.md
├── docs/
│   ├── ARCHITECTURE.md           # Clean-room HyperOS/MIUI Camera UI/UX blueprint
│   └── CAMERA_HAL_PORTING.md     # Hardware-verified MT6789 (tanzanite) ISP/HAL roadmap
└── Sources/
    ├── App/
    │   └── MiuiCamApp.swift      # Entry point & backend auto-selection
    ├── Core/
    │   ├── CameraState.swift           # Mode, lens, zoom, flash, HDR, timer, Pro params
    │   └── CameraBackendProtocol.swift # Hardware-agnostic backend contract
    ├── Backends/
    │   ├── MockCameraBackend.swift     # Default HakiOS mock viewfinder & capture backend
    │   ├── AVFoundationBackend.swift   # Standard AVFoundation shim for future FigCapture HAL
    │   └── MtkCameraHALBridge.swift    # Bridge to /dev/mtkcam0 & userspace mtkcamd IPC
    ├── UI/
    │   ├── Components/
    │   │   ├── TopControlBar.swift
    │   │   ├── ShutterButton.swift
    │   │   ├── ModeCarousel.swift
    │   │   ├── ZoomSelector.swift
    │   │   └── ProControlsBar.swift
    │   ├── Theme/
    │   │   └── CamTheme.swift
    │   └── CameraRootView.swift
    └── Resources/
        └── Info.plist
```

## Documentation

- **UI/UX Architecture & Palette:** [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- **MT6789 Camera ISP / HAL Bring-Up (`tanzanite`):** [docs/CAMERA_HAL_PORTING.md](docs/CAMERA_HAL_PORTING.md)

## Clean-Room Disclaimer

This repository contains **zero proprietary Xiaomi, MIUI/HyperOS, Leica, or MediaTek binaries, APKs, DEX bytecode, firmware blobs, fonts, shutter sounds, watermarks, or extracted image assets**. All Swift source code and documentation are original clean-room implementations.
