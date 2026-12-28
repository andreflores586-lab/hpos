# Changelog

All notable changes to **HPOS** are documented in this file.

## [1.0.0] - 2026-12-28

### Added
- **Reproducible Debian 13 (Trixie, Linux 6.12 LTS) Build Pipeline**: Containerized `mmdebstrap` + `zstd` SquashFS + dual standalone UEFI GRUB (`BOOTX64.EFI` + `BOOTIA32.EFI`) hybrid Live + Installer ISO builder (`make build`).
- **2 GB RAM & 32 GB eMMC Optimizations**:
  - 3 GB (`ram * 1.5`) `zstd` ZRAM swap (priority 100), `vm.swappiness=130`, `vm.page-cluster=0`, `earlyoom`, and 2 GB installed fallback `/swapfile` (priority 10).
  - `ext4` with `noatime,commit=60`, weekly `fstrim.timer`, and 64 MiB `journald` cap.
- **HP x2 Detachable `10-p000np` Hardware Support**:
  - Intel Dual Band Wireless-AC `3165` (`iwlwifi` + power-save stability tuning) & Intel Bluetooth.
  - Realtek `bytcr-rt5640` audio/headphone/mic via clean ALSA UCM + PipeWire/WirePlumber + `rtkit`, starting unmuted at a gentle `40%` volume.
  - Native USB UVC `HP TrueVision HD` webcam and Intel HD 400 Gen8 VA-API (`i965`).
  - Synaptics `SYNP1000` touchscreen + stylus rotation synced natively with `wlroots` `mapToOutput` and accelerometer auto-rotation (`hpos-autorotate` / `hpos-rotate`).
  - Backlight `udev` rule (`90-hpos-backlight.rules`) enabling non-root `Fn+F2`/`Fn+F3` brightness and `Fn+F6`/`F7`/`F8` volume/mute keys with replacing Mako OSD notifications (`hpos-osd`).
- **Hybrid Touch Wayland Desktop (`Labwc` + `Waybar`)**:
  - Custom ColorHunt palette (`#39B1D1`, `#D6FB61`, `#F6850C`, `#DE3E3E` on `#10151E`) with native 1280×800 Frosted Obsidian Hexagons wallpaper.
  - System-wide **AnnotationMono Nerd Font** (`AnnotationM Nerd Font` & `AnnotationM Nerd Font Mono`).
  - Touch-friendly native Wayland GTK3 + `GtkLayerShell` Volume & Brightness dropdown sliders (`hpos-sliders`).
  - Focus-or-launch top bar buttons (`hpos-app-toggle` + `wlrctl`) for **AG** (`https://antigravity.google.com`), **Web** (Chromium default, single sleek tab bar), and **Terminal** (`foot` with `alpha=0.88` transparency), excluded from `wlr/taskbar` to prevent bar overflow.
  - macOS/Android-style touchscreen navigation gestures (`hpos-gestures` via `lisgd` + `wtype`) that rotate automatically with the screen.
  - Guided offline Live-to-eMMC installer (`hpos-install`) and hardware diagnostic utility (`hpos-hardware-check`).
- **Automated Verification**: QEMU OVMF UEFI live boot test (`make test-live`), 32 GB virtual disk unattended install & boot test (`make test-install`), and static lint suite (`make lint`).
