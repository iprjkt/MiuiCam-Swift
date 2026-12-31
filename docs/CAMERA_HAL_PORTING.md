# MT6789 Camera ISP / HAL Bring-Up Plan (HakiOS / `tanzanite`)

This document is the hardware-verified engineering roadmap for bringing up the Xiaomi Redmi Note 14 4G (`tanzanite`, MediaTek `MT6789` / Helio G99-Ultra) camera subsystem under **HakiOS** (Apple XNU `xnu-8796.121.2` / iOS 16.5 userland) and connecting it to `MiuiCam-Swift`.

Every physical address, IRQ, clock gate, I2C bus, GPIO pinmux, and PMIC regulator below was verified directly against `tanzanite.dts` and `tanzanite-overlay.dts` (`evernight-gki`) and aligned with HakiOS `devices/tanzanite/board.toml`.

---

## 1. Hardware & Device Tree Inventory (`tanzanite` / `MT6789`)

### 1.1. Camera Sensors & Actuators (`kd_camera_hw1`)

| Slot | Role | Sensor Drivers (Multi-Source) | Expected `chip_id` | I2C Bus (MMIO) | I2C Clock | DTS Addr | EEPROM | AF VCM |
|---|---|---|---|---|---|---|---|---|
| `cam0` | Rear Main (108 MP, 4-lane CSI-2) | `s5khm6_ofilm`, `s5khm6_aac`, `s5khm6_sunny` (Samsung ISOCELL HM6) | `0x1AD6` (reg `0x0000`) | `i2c2` (`0x11eb0000`) | `1 MHz` (`0xf4240`) | `0x1a` (sensor 7-bit `0x2d` / `0x10` / `0x56`) | `0x50` (`i2c2`) | `0x18` (`camera_main_af`, `i2c2`), `0x0c` (`camera_main_three_af`, `i2c2`) |
| `cam1` | Front (20 MP, 4-lane CSI-2) | `ov20b40_ofilm`, `ov20b40_sunny` (OmniVision OV20B40) | `0x20B4` / `0x5620` (reg `0x300A..0x300C`) | `i2c4` (`0x11eb1000`) | `400 kHz` (`0x61a80`) | `0x1a` (sensor 7-bit `0x36` / `0x10`) | `0x51` (`i2c4`) | Fixed focus |
| `cam2` | Rear Depth (2 MP, 1-lane CSI-2) | `ov02f1b_aac`, `ov02f1b_sunny` (OmniVision OV02F1B) | `0x5602` (reg `0x02..0x03`) | `i2c4` (`0x11eb1000`) | `400 kHz` (`0x61a80`) | `0x78` (`camera_main_two`) | `0x52` (`i2c4`) | Fixed focus |
| `cam3` | Rear Macro (2 MP, 1-lane CSI-2) | `sc202v_truly`, `sc202v_aac`, `sc202v_truly2` (SmartSens SC202V) | `0xEB52` (reg `0x3107..0x3108`) | `i2c8` (`0x11eb2000`) | `400 kHz` (`0x61a80`) | `0x6c` (`camera_sub_two`) | `0x53` (`i2c8`) | Fixed focus |

> **Flash / Torch LED:** Already brought up in HakiOS (`torch=3`) via SouthChip `SC6601` sub-PMIC on `i2c5` (`0x11017000`) @ `0x61`.

### 1.2. GPIO Pinmux & Power Rails

On `tanzanite`, sensor power rails (`VCAMA`, `VCAMD`, `VCAMIO`) are gated through dedicated external LDO enable GPIOs (rather than directly via MT6366 LDOs), except `cam0` autofocus (`AFVDD`), which uses a PMIC regulator. MT6366 also provides `ldo_vcama1` (`1.8–3.0 V`), `ldo_vcama2` (`1.8–3.0 V`), `ldo_vcamd` (`0.9–1.8 V`), and `ldo_vcamio` (`1.8 V` fixed) over `pwrap@10026000`.

| Slot | MCLK Pin (Func 1) | RST Pin (Func 0) | `VCAMA` Enable GPIO | `VCAMD` Enable GPIO | `VCAMIO` Enable GPIO | `AFVDD` |
|---|---|---|---|---|---|---|
| `cam0` (Main) | GPIO 128 (`0x80`, 2/4/6/8 mA) | GPIO 20 (`0x14`) | GPIO 151 (`0x97`) | GPIO 15 (`0x0f`) | GPIO 159 (`0x9f`) | PMIC regulator (`cam0_pin_vcamaf`) |
| `cam1` (Front) | GPIO 126 (`0x7e`, 2/4/6/8 mA) | GPIO 16 (`0x10`) | GPIO 19 (`0x13`) | GPIO 153 (`0x99`) | GPIO 159 (`0x9f`) | — |
| `cam2` (Depth) | GPIO 129 (`0x81`, 2/4/6/8 mA) | GPIO 22 (`0x16`) | GPIO 19 (`0x13`) | — | GPIO 159 (`0x9f`) | — |
| `cam3` (Macro) | GPIO 127 (`0x7f`, 2/4/6/8 mA) | GPIO 18 (`0x12`) | GPIO 19 (`0x13`) | — | GPIO 159 (`0x9f`) | — |

> Note: GPIO 159 (`VCAMIO`) is shared across all four slots (`cam0..3`), and GPIO 19 (`VCAMA`) is shared across `cam1..3`. Power sequencing in XNU **must** reference-count shared rail GPIOs so disabling a secondary sensor never browns out an active primary sensor.

### 1.3. `MT6789` Camera Subsystem MMIO, Power Domains, Clocks & IRQs

| Block | Physical Base | Size | GIC SPI IRQ | Power Domain (`scpsys@10006000`) | SMI / LARB | Role |
|---|---|---|---|---|---|---|
| `camisp_legacy` / `camsys_main` | `0x1a000000` | `0x10000` | — | PD `0x0c` (`CAM`) | LARB13 (`0x1a001000`), LARB14 (`0x1a002000`) | Top CAMSYS config & clock gates (`CAMSYS_MAIN_CG`) |
| `seninf_top` | `0x1a004000` | `0x1000` | — | PD `0x0c` (`CAM`) | — | CSI-2 D-PHY/C-PHY receiver & MUX (`seninf_max_num = 6`) |
| `cam_smi_3x1_sub_comm1` | `0x1a00c000` | `0x1000` | — | PD `0x0c` (`CAM`) | Common ID 6 | SMI sub-common for LARB14 & LARB16 |
| `cam_smi_4x1_sub_comm0` | `0x1a00d000` | `0x1000` | — | PD `0x0c` (`CAM`) | Common ID 7 | SMI sub-common for LARB13 & LARB17 |
| `smi_larb13` | `0x1a001000` | `0x1000` | — | PD `0x0c` (`CAM`) | LARB 13 | DMA arbiter for `CAMSV` channels & `CAMSYS` |
| `smi_larb14` | `0x1a002000` | `0x1000` | — | PD `0x0c` (`CAM`) | LARB 14 | Secondary CAMSYS DMA arbiter |
| `smi_larb16` | `0x1a00f000` | `0x1000` | — | PD `0x0d` (`CAM_RAWA`) | LARB 16 | RAW-A DMA arbiter |
| `smi_larb17` | `0x1a010000` | `0x1000` | — | PD `0x0e` (`CAM_RAWB`) | LARB 17 | RAW-B DMA arbiter |
| `cam1_legacy` (RAW-A) | `0x1a030000` | `0x8000` | SPI `0x160` (352) | PD `0x0d` (`CAM_RAWA`) | LARB 16 | Full ISP RAW-A pipeline (not required for Stage 1) |
| `cam2_legacy` (RAW-B) | `0x1a050000` | `0x8000` | SPI `0x161` (353) | PD `0x0e` (`CAM_RAWB`) | LARB 17 | Full ISP RAW-B pipeline (not required for Stage 1) |
| `camsv2_legacy` | `0x1a092000` | `0x1000` | SPI `0x167` (359) | PD `0x0c` (`CAM`) | LARB 13 | **Minimal RAW DMA receiver channel 2 (Stage 1 target)** |
| `camsv3_legacy` | `0x1a093000` | `0x1000` | SPI `0x168` (360) | PD `0x0c` (`CAM`) | LARB 13 | Minimal RAW DMA receiver channel 3 |
| `camsv4_legacy` | `0x1a094000` | `0x1000` | SPI `0x169` (361) | PD `0x0c` (`CAM`) | LARB 13 | Minimal RAW DMA receiver channel 4 |
| `camsv5_legacy` | `0x1a095000` | `0x1000` | SPI `0x16a` (362) | PD `0x0c` (`CAM`) | LARB 13 | Minimal RAW DMA receiver channel 5 |
| `camsv6_legacy` | `0x1a096000` | `0x1000` | SPI `0x16e` (366) | PD `0x0c` (`CAM`) | LARB 13 | Minimal RAW DMA receiver channel 6 |
| `camsv7_legacy` | `0x1a097000` | `0x1000` | SPI `0x16f` (367) | PD `0x0c` (`CAM`) | LARB 13 | Minimal RAW DMA receiver channel 7 |
| `mm_iommu` | `0x14016000..0x1401a000` | `0x1000` ea | — | `DISPSYS` | M4U | Multimedia IOMMU (configure bypass / PA identity or linear IOVA for LARB13) |

**Required Clocks (`topckgen@10000000` & `camsys_main@1a000000`):**
- `TOPCKGEN`: `TOP_MUX_SENINF`, `TOP_MUX_SENINF1..3`, `TOP_MUX_CAMTG`, `TOP_MUX_CAMTG2..4`, `TOP_MUX_CAMTM`, `TOP_CLK26M`, `TOP_UNIVP_192M_D4/D8/D16/D32` (24 MHz sensor MCLK source via `192 MHz / 8`).
- `CAMSYS_MAIN_CG` (`0x1a000000`): ungate `CAMSYS_LARB13_CGPDN` (bit 0), `CAMSYS_LARB14_CGPDN` (bit 1), `CAMSYS_CAM_CGPDN` (bit 2), `CAMSYS_CAMTG_CGPDN` (bit 3), `CAMSYS_SENINF_CGPDN` (bit 4), `CAMSYS_CAMSV1..3_CGPDN` (bits 5–7), `CAMSYS_MAIN_CAM2MM_GALS_CGPDN` (bit 10).
- `IMP_IIC_WRAP_EN` (`0x11eb4000`): clock gates for `i2c2`, `i2c4`, `i2c8` (same pattern as existing HakiOS I2C0/I2C5/I2C6 drivers).

---

## 2. Staged Bring-Up Architecture (Bottom-Up)

Rather than porting MediaTek's massive multi-pass `CAMSYS RAW-A/B` + `IMGSYS` + `DIP` + proprietary 3A blobs into XNU, bring-up uses **SENINF -> CAMSV direct RAW10 DMA -> userspace NEON ISP daemon -> `MiuiCam-Swift`**.

```text
┌────────────────────────────────────────────────────────────────────────────┐
│ XNU Kernel (HakiOS, xnu-8796.121.2)                                        │
│                                                                            │
│  [1] mtk_cam_power.c   : GPIO refcounted rails + MCLK 24MHz + SCPSYS PD_CAM│
│  [2] mtk_cam_i2c.c     : I2C2/4/8 probe (S5KHM6 / OV20B40 / SC202V) + VCM  │
│  [3] mtk_seninf.c      : CSI-2 D-PHY RX + SENINF_MUX -> CAMSV2 routing     │
│  [4] mtk_camsv.c       : CAMSV2 IMGO DMA ring (3x contiguous PA buffers)   │
│                          + SPI 359 (0x167) SOF/PASS1_DONE IRQ handler      │
│  [5] /dev/mtkcam0      : Minimal char device / ioctl + mmap ring buffer    │
└───────────────────────────────────────┬────────────────────────────────────┘
                                        │ ioctl + mmap (RAW10 frames)
                                        ▼
┌────────────────────────────────────────────────────────────────────────────┐
│ Userspace Daemon (mtkcamd, ARM64 NEON on Cortex-A76/A55)                   │
│                                                                            │
│  - Unpacks MIPI RAW10 -> 16-bit Bayer -> fast 2x2 bilinear NEON demosaic   │
│  - Lightweight 3A loop: AE (luma -> sensor exposure/gain ioctl),           │
│    AWB (gray-world RGB gains), manual Focus (VCM DAC ioctl)                │
│  - Outputs BGRA/NV12 preview frames to shared memory / Mach/Unix socket    │
│  - Full-frame JPEG/HEIF encode via ImageIO -> /private/var/mobile/Media/DCIM│
└───────────────────────────────────────┬────────────────────────────────────┘
                                        │ Unix socket + mmap preview surface
                                        ▼
┌────────────────────────────────────────────────────────────────────────────┐
│ MiuiCam-Swift (Sources/Backends/MtkCameraHALBridge.swift)                  │
│  - Implements CameraBackendProtocol                                        │
│  - Maps Pro Mode (ISO, Shutter, EV, WB, Focus) -> daemon control packets   │
└────────────────────────────────────────────────────────────────────────────┘
```

---

## 3. Detailed Kernel Bring-Up Steps

### Stage 4.1 — Power Sequencing & I2C Sensor Probe (`cam0` `S5KHM6` first)
1. **Enable `IMP_IIC_WRAP_EN` (`0x11eb4000`) clocks** for `i2c2` (`0x11eb0000`), `i2c4` (`0x11eb1000`), `i2c8` (`0x11eb2000`).
2. **Power-up sequence for `cam0` (`S5KHM6`):**
   - Drive `RST` (GPIO 20) **LOW** (`output-low`).
   - Enable `VCAMIO` (GPIO 159 **HIGH** -> `1.8 V`), wait `1 ms`.
   - Enable `VCAMA` (GPIO 151 **HIGH** -> `2.8 V`) and `VCAMD` (GPIO 15 **HIGH** -> `1.05 V`), wait `2 ms`.
   - Enable `CAMTG` 24 MHz clock (`TOP_UNIVP_192M_D8`) and switch GPIO 128 pinmux to `func 1` (`4 mA` drive).
   - Wait `2 ms`, then release `RST` (GPIO 20 **HIGH**), wait `5 ms` for sensor internal boot.
3. **Probe `chip_id` over `i2c2`:** Read 16-bit big-endian register `0x0000` (expect `0x1AD6` for `S5KHM6`). Log result via `kprintf` and expose a read-only `sysctl kern.hakios.cam_probe` for quick verification over SSH.
4. **Power-down sequence:** Reverse order (`RST LOW` -> `MCLK off` -> `VCAMD LOW` -> `VCAMA LOW` -> `VCAMIO LOW` when refcount hits 0) to guarantee zero leakage current.

### Stage 4.2 — `SENINF` + `CAMSV2` Minimal Raw Frame Capture
1. **Power & Clocks:** Power on `MT6789_POWER_DOMAIN_CAM` (PD `0x0c` in `scpsys@10006000`), ungate `CAMSYS_MAIN_CG` bits `0, 1, 2, 3, 4, 6, 10`, enable `TOP_MUX_SENINF` & `TOP_MUX_CAMTM`.
2. **LARB13 & IOMMU Bypass:** Enable LARB13 (`0x1a001000`) port for `CAMSV2_IMGO` in physical-address bypass mode (or map a `32 MiB` contiguous `IOMemoryDescriptor` / DMA pool inside HakiOS 8 GB RAM — well below `0x23f000000`, keeping physical DMA addresses 32-bit safe under `0x100000000` if LARB13 uses 32-bit base registers!).
3. **CSI-2 Receiver (`seninf_top@1a004000`):**
   - Configure CSI-2 4-lane D-PHY timing for `S5KHM6` 2×2/3×3 binned preview mode (`1920 × 1440` or `2000 × 1500` @ 30 FPS, `RAW10`, low CSI lane rate first to maximize bring-up margin).
   - Route `SENINF_MUX` -> `CAMSV2` (`0x1a092000`).
4. **CAMSV2 DMA Ring (`0x1a092000`, GIC SPI `0x167` / 359):**
   - Allocate 3× contiguous RAW10 frame buffers (e.g., `2000 × 1500 × 10 / 8 = 3.75 MB` each -> ~`12 MB` total).
   - Configure `CAMSV_TG` grab window, `CAMSV_IMGO_BASE_ADDR`, `CAMSV_IMGO_STRIDE`, `CAMSV_IMGO_XSIZE`/`YSIZE`, and unmask `PASS1_DONE` + `SOF` interrupts.
   - Start sensor streaming (`S5KHM6` reg `0x0100 = 0x0100`); confirm `PASS1_DONE` IRQ increments and DMA buffer contains non-zero Bayer data.
5. **Character Device Contract (`/dev/mtkcam0`):**
   - `MTKCAM_IOC_OPEN_SENSOR(slot, mode)` — power up sensor, program register table, start SENINF+CAMSV2.
   - `MTKCAM_IOC_SET_CONTROL(id, value)` — exposure time (`us`), analog gain (`100 = 1x`), VCM focus position (`0..1023`), flash/torch sync.
   - `MTKCAM_IOC_DQBUF` / `MTKCAM_IOC_QBUF` — dequeue/requeue latest RAW10 frame index + timestamp + stride.
   - `mmap()` — zero-copy mapping of the 3-slot RAW10 ring buffer into `mtkcamd`.

### Stage 4.3 — Userspace Camera Daemon (`mtkcamd`) & NEON Software ISP
- **Why CPU NEON instead of Mali GPU shaders:** `Mali-G57 MC2` is busy compositing SpringBoard + UI at 60 FPS under Panfrost; 2× Cortex-A76 cores have ample NEON throughput to demosaic `1280 × 960` / `1920 × 1440` RAW10 -> BGRA/NV12 in `< 6 ms` per frame.
- **Pipeline per frame:**
  1. Unpack packed MIPI `RAW10` (4 pixels per 5 bytes) with `vld1q_u8` + shift/mask.
  2. Subtract sensor black level (`BLC`, typically `64` in 10-bit).
  3. Apply per-channel AWB gains (`R`, `G`, `B`) + simple 3×3 sRGB CCM + 256-entry sRGB gamma LUT.
  4. Fast 2×2 bilinear demosaic into `BGRA8888` (preview) or `NV12` (video encoder input).
- **Minimal 3A Loop (every 3rd frame):**
  - **AE:** Compute center-weighted average luma; adjust `S5KHM6` coarse integration time (`0x0202`) & analog gain (`0x0204`) smoothly unless Pro Mode overrides `S` or `ISO`.
  - **AWB:** Gray-world channel averages clamped to `[2400K, 8000K]` unless Pro Mode overrides `WB`.
  - **AF:** Contrast-detect hill climb over `camera_main_af@18` VCM DAC on tap-to-focus, or direct manual DAC mapping in Pro Mode `F`.
- **IPC to `MiuiCam-Swift`:**
  - Unix domain socket (`/private/var/run/mtkcamd.sock`) for control JSON/binary commands + shared memory file (`/private/var/tmp/mtkcam_preview.shm`, double-buffered BGRA) read by `MtkCameraHALBridge.swift`.

### Stage 4.4 — Still Capture & Media Storage
- On shutter press: capture next settled RAW10 frame (or switch to high-res burst/remosaic mode), run full-quality demosaic + 3×3 CCM + gamma, encode JPEG via Apple `ImageIO` (`CGImageDestination`) with EXIF metadata (`ISO`, `ExposureTime`, `FocalLength`), and save into `/private/var/mobile/Media/DCIM/100APPLE/` (persistent ext2 `/private/var`).
- Future `AVFoundationBackend` can wrap the same `mtkcamd` IPC behind a `cameracaptured` / `mediaserverd` shim so third-party iOS apps can also access the camera.

---

## 4. Thermal & Hardware Safety Rules

1. **No CPU Overclock:** Keep HakiOS `mtk_cpufreq=2` stock OPP caps (never force `2.7 GHz` profiles) because full PMIC thermal throttling & DVFS voltage droop guards are not yet enabled.
2. **Guaranteed Power-Down on Close / Crash:** Kernel `/dev/mtkcam0` `close()` hook must unconditionally stop `CAMSV2` DMA, gate `MCLK`, and power down sensor rails so a userspace crash never leaves `S5KHM6` drawing heat or writing stray DMA into RAM.
3. **32-Bit Safe DMA Pool:** Allocate CAMSV DMA buffers from low physical RAM (`< 4 GiB`, inside HakiOS Rank 0 pool) and strictly outside all 7 `reserved_ram` holes listed in `devices/tanzanite/board.toml`.

---

## 5. Bring-Up Milestone Checklist

- [ ] **M1 (I2C Probe):** `S5KHM6` (`0x1AD6` on `i2c2`), `OV20B40` (`i2c4`), and `SC202V` (`i2c8`) `chip_id` read cleanly inside XNU.
- [ ] **M2 (Power & MCLK):** `24 MHz` `MCLK` + refcounted GPIO power rails (`VCAMIO`/`VCAMA`/`VCAMD`) toggle cleanly with zero brownout or power leak on release.
- [ ] **M3 (CAMSV2 IRQ & DMA):** `CAMSV2` (`0x1a092000`, SPI `359`) fires `PASS1_DONE` IRQs while streaming with non-zero RAW10 frame payloads.
- [ ] **M4 (Host Decode Test):** Single dumped `RAW10` frame pulled over SSH (`root@192.168.7.2`) decodes into a recognizable RGB image on the host.
- [ ] **M5 (Live Preview):** `mtkcamd` NEON pipeline streams `15–30 FPS` live preview into `MiuiCam-Swift` via `MtkCameraHALBridge.swift`.
- [ ] **M6 (Still Capture):** Shutter button saves valid JPEG photos with EXIF metadata to `/private/var/mobile/Media/DCIM/`.
- [ ] **M7 (Pro Mode Hardware Control):** Manual `ISO`, `Shutter Speed`, `EV`, `WB`, and `Focus` sliders in `MiuiCam-Swift` visibly alter sensor registers & VCM lens position in real time.
