# MiuiCam-Swift — Clean-Room UI/UX Architecture Blueprint

> **Clean-Room Policy:** This blueprint documents layout hierarchy, interaction flows, spacing proportions, mode state machines, and color tokens observed during UI/UX study of HyperOS/MIUI Camera for `tanzanite` (Redmi Note 14 4G). All Swift, SwiftUI, UIKit, and C/Objective-C bridge code in `Sources/` is written from scratch with zero copied proprietary code, shaders, sounds, fonts, watermarks, or extracted image assets.

---

## 1. Platform & Performance Constraints

- **Target OS:** HakiOS (iOS 16.5 / Darwin 22.5.0 / `xnu-8796.121.2`, non-PAC ARMv8.2-A).
- **SwiftUI / UIKit API Floor:** **iOS 16.5 strictly.**
  - Use `ObservableObject`, `@StateObject`, `@ObservedObject`, and `@Published` (no iOS 17+ `@Observable`, `ContentUnavailableView`, `.scrollPosition`, or `.sensoryFeedback`).
  - Use `UIImpactFeedbackGenerator` / `UISelectionFeedbackGenerator` directly for haptics (verified working on `tanzanite` via MT6366 `LDO_VIBR`, `haptic=5`).
- **Display Geometry (`tanzanite`):** `1080 × 2400` AMOLED (`3×` scale -> `360 × 800 pt` / iOS `375 × 812 pt` logical canvas), top Dynamic Island / status bar inset, bottom home indicator inset.
- **GPU Budget (`Mali-G57 MC2`, Panfrost Metal):**
  - Avoid stacked `Material` / `.ultraThinMaterial` blur layers over the live viewfinder; prefer flat dark translucent fills (`rgba(0, 0, 0, 0.36)` / `0.55`) and `1 pt` crisp hairlines.
  - Keep animations short, GPU-cheap (`0.18–0.24 s` easeOut), and avoid continuous offscreen Metal blur passes or shadow blurs on rapidly animating dials.
  - Thermal safety: never force CPU overclock profiles during viewfinder/ISP testing.

---

## 2. Visual Design System & Color Tokens

Derived from HyperOS Camera's dark studio palette (pure black letterbox canvas for AMOLED power efficiency + warm signature yellow active accent):

| Token | Hex (ARGB / sRGB) | Usage |
|---|---|---|
| `canvasBlack` | `#FF000000` | Root background, top/bottom letterbox bars |
| `accentYellow` | `#FFFFCE16` | Active mode text, active zoom pill, active Pro parameter value, focus reticle |
| `accentAmber` | `#FFFFB700` | Secondary highlight (HDR/AI active badge, EV sun icon, timer indicator) |
| `recordRed` | `#FFE11B1B` | Video shutter core, active recording badge & timer dot |
| `textPrimary` | `#FFFFFFFF` | Top bar icons, Pro parameter labels, active shutter ring |
| `textSecondary` | `#C0FFFFFF` | Inactive mode carousel items, secondary controls |
| `textMuted` | `#80FFFFFF` | Disabled states, subtle tick marks |
| `capsuleDark` | `#5C000000` | Translucent dark pills (zoom bar, floating chips, Pro pill chips) |
| `panelScrim` | `#8C000000` | Expandable top drawer (`More` settings strip), Pro dial tray |
| `hairline` | `#26FFFFFF` | Subtle borders on circular gallery/flip buttons and mode pills |

---

## 3. Screen Layout Hierarchy

The camera screen is organized as a single edge-to-edge vertical `ZStack` with non-overlapping safe-area bands so the viewfinder maintains exact photographic framing (`4:3`, `16:9`, `1:1`, or `Full`):

```text
┌─────────────────────────────────────────────┐
│ Safe Area Top (Status Bar / Punch Hole)     │
├─────────────────────────────────────────────┤
│ TopControlBar (48 pt)                       │
│  [Flash] [HDR] [AI] [Ratio] [Timer] [≡]     │
│  (expandable quick-options drawer below)    │
├─────────────────────────────────────────────┤
│                                             │
│             Viewfinder Surface              │
│   - Aspect-masked preview (4:3 / 16:9 / 1:1)│
│   - Optional Rule-of-Thirds grid overlay    │
│   - Tap-to-focus yellow reticle + EV slider │
│   - Video recording timer pill (top-center) │
│   - Macro / 108MP / Night status pill       │
│                                             │
│             [ZoomSelector Pill]             │
│           (0.6x)  1x   2x   3x              │
├─────────────────────────────────────────────┤
│ ProControlsBar (only in .pro mode, ~108 pt) │
│  - Interactive horizontal ruler dial        │
│  - [WB] [F] [S] [ISO] [EV] parameter strip  │
├─────────────────────────────────────────────┤
│ ModeCarousel (40 pt)                        │
│   Pro  Video  [Photo]  Portrait  Night  ... │
├─────────────────────────────────────────────┤
│ Bottom Shutter Dock (96 pt)                 │
│  [Gallery Thumb]  ((Shutter))  [Flip Cam]   │
│  (during Video rec: [Pause] [■ Stop] [Snap])│
├─────────────────────────────────────────────┤
│ Safe Area Bottom (Home Indicator)           │
└─────────────────────────────────────────────┘
```

### Aspect Ratio Framing Rules
- **4:3 (Default for Photo / Pro / Portrait / Night / 108MP):** Sits cleanly between `TopControlBar` and the bottom control dock with pure black letterbox bars.
- **16:9 (Default for Video):** Expands vertically to `9:16` portrait framing with translucent top/bottom overlays.
- **1:1:** Centered square crop mask inside the viewfinder frame.
- **Full:** Edge-to-edge fill (`20:9` on `tanzanite`) with translucent `capsuleDark` controls floating over the preview.

---

## 4. Camera Modes & Capabilities

| Mode | Identifier | Default Aspect | Zoom Stops (`tanzanite`) | Notes |
|---|---|---|---|---|
| **Pro** | `.pro` | `4:3` | `1x`, `2x`, `3x` (up to `10x`) | Exposes `WB`, `F` (Focus), `S` (Shutter), `ISO`, `EV` dials + optional RAW10 toggle & lens selector (`W` / `Macro`) |
| **Video** | `.video` | `16:9` | `1x`, `2x`, `3x` (up to `6x`) | Red inner shutter button; morphs into rounded red stop square during recording + pause & still-snapshot side buttons |
| **Photo** | `.photo` | `4:3` | `1x`, `2x`, `3x` (up to `10x`) | Primary still mode; supports Flash, HDR, AI scene, Aspect Ratio, Timer, Macro toggle |
| **Portrait** | `.portrait` | `4:3` | `1x`, `2x` | Simulated bokeh depth indicator (`f/1.4`–`f/16` aperture badge), uses main (`cam0`) + depth (`cam2`) once HAL is up |
| **Night** | `.night` | `4:3` | `1x`, `2x` | Multi-frame long-exposure countdown ring around shutter |
| **108MP** | `.ultraHD` | `4:3` | `1x` | Full-resolution `S5KHM6` remosaic mode (`12000 × 9000` target) |
| **Panorama** | `.panorama` | `16:9` | `1x` | Horizontal alignment guide strip in viewfinder |
| **Documents** | `.documents` | `4:3` | `1x`, `2x` | High-contrast edge/framing guide |

> **Hardware Note for `tanzanite`:** Redmi Note 14 4G ships with `S5KHM6` (108 MP rear main, `cam0`), `OV20B40` (20 MP front, `cam1`), `OV02F1B` (2 MP depth, `cam2`), and `SC202V` (2 MP macro, `cam3`) — no ultrawide lens. The `ZoomSelector` adapts dynamically to the active backend's reported lens list (defaulting to `1x / 2x / 3x` on `tanzanite`, and automatically exposing `0.6x` when a backend advertises an ultrawide sensor).

---

## 5. Component Specifications

### 5.1. `TopControlBar`
- Horizontal 6-slot strip (`height: 44 pt`, horizontal padding `16 pt`):
  1. **Flash:** Cycles `Off` -> `Auto` -> `On` -> `Torch` (shows amber tint when active; maps to `SC6601` torch/flash on `tanzanite`).
  2. **HDR:** Cycles `Off` -> `Auto` -> `On` (hidden in `Video` / `Panorama`).
  3. **AI:** Toggles AI scene enhancement badge (amber pill when enabled).
  4. **Aspect Ratio:** Cycles `4:3` -> `16:9` -> `1:1` -> `Full` (in `Video`, switches resolution/FPS badge `1080p 30` / `1080p 60`).
  5. **Timer:** Cycles `Off` -> `3s` -> `5s` -> `10s`.
  6. **Quick Drawer (`chevron.down` / `line.3.horizontal`):** Toggles a compact inline tray below the top bar for `Grid` (Rule of Thirds), `Macro` (`cam3`), `RAW` (in Pro), `Histogram` toggle, and `Settings` sheet.

### 5.2. `ZoomSelector`
- Floating capsule (`capsuleDark`, `height: 34 pt`, `cornerRadius: 17 pt`) centered `14 pt` above the bottom dock / Pro bar.
- Circular preset chips (`28 × 28 pt`): active chip shows `#FFCE16` text with `1x` / `2.0x` label and a subtle `#26FFFFFF` circular halo; inactive chips show compact `1`, `2`, `3` numerals in `textSecondary`.
- Supports pinch-to-zoom anywhere on the viewfinder (`1.0x`–`10.0x` continuous clamping) with smooth live readout inside the active chip.

### 5.3. `ProControlsBar`
- Appears exclusively in `.pro` mode directly above `ModeCarousel`.
- **Parameter Selector Strip (5 items):**
  - `WB` — White Balance (`Auto`, `2400K`–`8000K` in `200K` steps)
  - `F` — Manual Focus (`Auto`, `0.00` macro to `1.00` infinity -> maps to `camera_main_af@18` VCM DAC)
  - `S` — Shutter Speed (`Auto`, `1/4000s` down to `30s` -> maps to sensor line-exposure registers)
  - `ISO` — Sensitivity (`Auto`, `50`, `100`, `200`, `400`, `800`, `1600`, `3200`, `6400` -> maps to sensor analog/digital gain)
  - `EV` — Exposure Compensation (`-4.0` to `+4.0` in `0.3` EV steps)
- Tapping any parameter opens an inline **horizontal ruler dial** (`height: 46 pt`) above the strip with major/minor tick marks, `Auto` quick-reset pill on the left, live numeric readout in `#FFCE16`, and tick-step selection haptics.

### 5.4. `ModeCarousel`
- Horizontally scrollable single-row strip (`height: 40 pt`) with centered snap alignment.
- Active mode uses `13.5 pt` semibold `#FFCE16` with a subtle `4 × 4 pt` yellow dot indicator underneath; inactive modes use `13.5 pt` medium `#C0FFFFFF`.
- **Viewfinder Horizontal Swipe Gesture:** Swiping left/right across the viewfinder switches to the next/previous mode with haptic feedback and smoothly centers the active item in `ModeCarousel`.

### 5.5. `ShutterButton` & Bottom Dock
- Three-column dock (`height: 96 pt`):
  - **Left:** `48 × 48 pt` circular Gallery thumbnail preview of the latest captured photo/placeholder (tapping opens a lightweight in-app review sheet).
  - **Center:** `74 × 74 pt` outer white ring (`3.5 pt` stroke) + `60 × 60 pt` inner disc:
    - Photo / Pro / Portrait / Night / 108MP: solid white disc with scale-down press animation (`0.88×`) + brief capture flash overlay on the viewfinder.
    - Video (idle): `#E11B1B` red disc.
    - Video (recording): morphs smoothly into a `28 × 28 pt` `#E11B1B` rounded square (`cornerRadius: 7 pt`).
  - **Right:** `46 × 46 pt` circular `capsuleDark` Flip Camera button (`arrow.triangle.2.circlepath`) with 180° icon rotation on tap (switches `Rear` <-> `Front`). During active video recording, switches to a still-frame snapshot button.

---

## 6. Gesture & State Flow Architecture

```text
  User Input (UI Layer)
         │
         ▼
   CameraState (@MainActor ObservableObject)
   ├── mode, lensPosition, zoomFactor
   ├── flashMode, hdrMode, aiEnabled, aspectRatio, timerSeconds, gridEnabled
   ├── proSettings (WB, Focus, Shutter, ISO, EV, rawCapture)
   ├── focusPoint, exposureBias, isRecording, recordingDuration
   └── lastCapturePreview, backendStatus
         │
         │  (CameraBackendProtocol — strictly decoupled)
         ▼
  ┌────────────────────────┬───────────────────────────┬──────────────────────────┐
  │ MockCameraBackend      │ MtkCameraHALBridge        │ AVFoundationBackend      │
  │ (default on HakiOS     │ (/dev/mtkcam0 + userspace │ (future FigCapture /     │
  │  until kernel HAL up)  │  NEON ISP daemon IPC)     │  AVCaptureSession shim)  │
  └────────────────────────┴───────────────────────────┴──────────────────────────┘
```

- **Strict Layer Separation:** `Sources/UI/` imports only `SwiftUI` / `UIKit` and binds exclusively to `CameraState`. No UI view imports `AVFoundation`, `IOKit`, or MediaTek bridge headers.
- **Graceful Hardware Fallback:** At launch, `MiuiCamApp` probes for a live camera backend (`MtkCameraHALBridge` / `AVFoundationBackend`) and falls back transparently to `MockCameraBackend` with an unobtrusive status pill (`MOCK ISP` / `MT6789 HAL`) so the app is always testable on HakiOS even before kernel ISP drivers are loaded.
