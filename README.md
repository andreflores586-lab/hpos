# HPOS

**HPOS** is a reproducible, ultra-lightweight **Debian 13 (Trixie, Linux 6.12 LTS)** hybrid Live + Installer Linux OS tailored for the **HP x2 Detachable PC `10-p000np`** (`ProdID X9X00EA#AB9`).

Designed around **2 GB RAM** and **32 GB eMMC**, HPOS pairs a touch-friendly **Labwc** Wayland desktop with native Cherry Trail hardware support, compressed ZRAM, hardware-accelerated video playback, touchscreen gestures, and a guided offline eMMC installer.

---

## Hardware Support Matrix (`HP x2 10-p000np`)

| Subsystem | Hardware | HPOS Configuration |
| :--- | :--- | :--- |
| **CPU / GPU** | Intel Atom `x5-Z8350` + Intel HD 400 | Linux `6.12 LTS`, `intel-microcode`, `i965-va-driver-shaders` VA-API |
| **Memory** | 2 GB DDR3L | **3 GB (`ram * 1.5`) `zstd` ZRAM** (`prio 100`) + **2 GB `/swapfile`** (`prio 10`) + `earlyoom` |
| **Storage** | 32 GB eMMC (`BJNB4R`) | GPT + `ext4` (`noatime,commit=60`) + weekly `fstrim.timer` + 64 MiB `journald` cap |
| **Boot / UEFI** | 64-bit / 32-bit UEFI | Dual standalone GRUB (`BOOTX64.EFI` + `BOOTIA32.EFI`) on both ISO & installed ESP |
| **Wi-Fi & BT** | Intel Dual Band Wireless-AC `3165` | `firmware-iwlwifi`, `wpasupplicant`, `iwlmvm power_scheme=1` stability tuning, `bluez` + `blueman` |
| **Audio & Mic** | Realtek `bytcr-rt5640` (`DMIC1`) | Clean ALSA UCM (`alsa-ucm-conf`) + PipeWire + WirePlumber + `rtkit` (starts at gentle 40% vol) |
| **Camera** | HP TrueVision HD (`05c8:03a3`) | Native USB UVC + `v4l-utils` |
| **Touch & Stylus** | Synaptics `SYNP1000` (`06CB:17AD`) | Native `wlroots` `mapToOutput` rotation + `iio-sensor-proxy` auto-rotate + `wvkbd` OSK |
| **Keyboard Dock** | Elan `04f3:0755` (`pt` `#AB9`) | Portuguese (`pt`) layout, `Fn+F2/F3` backlight (`udev` rule), `Fn+F6/F7/F8` volume/mute OSD |

---

## Desktop & UX Highlights

- **Palette & Typography**: Custom dark ColorHunt palette (`#39B1D1`, `#D6FB61`, `#F6850C`, `#DE3E3E` on `#10151E`), native `1280×800` Frosted Obsidian Hexagons wallpaper, and **AnnotationMono Nerd Font** system-wide (`AnnotationM Nerd Font` & `AnnotationM Nerd Font Mono`).
- **Smart Top Bar (`Waybar`)**:
  - **`AG`**, **`Web`**, and **`>_`** focus-or-launch buttons (`hpos-app-toggle` + `wlrctl`) excluded from `wlr/taskbar` so the clock and right-side touch controls never shift off screen.
  - Tap **`Bri`** or **`Vol`** to open a native Wayland layer-shell dropdown popover (`hpos-sliders`) with touch-friendly drag sliders, Mute toggle, and Audio Mixer.
- **Browsers & Apps**:
  - **Chromium** as default browser with a single sleek tab bar (`serverDecoration="no"`), VA-API video decode, and capped disk caches.
  - **Google AI Antigravity** direct Web App launcher (`https://antigravity.google.com`).
  - **Firefox ESR** included as secondary browser (tuned for 2 GB RAM + Widevine DRM streaming).
  - **Terminal** (`foot`) with subtle transparency (`alpha=0.88`), plus `mpv` + `yt-dlp` (720p H.264 VA-API) and CLI coding kit (`git`, `tmux`, `neovim`, `micro`, `ripgrep`, `fzf`, `jq`, `btop`, `openssh-client`).
- **Window Management**: All normal application windows open maximized while dialogs stay natural size.

---

## Touchscreen Gestures (`hpos-gestures`)

Gestures automatically re-orient whenever you rotate the screen:

| Gesture | Action |
| :--- | :--- |
| **3-finger swipe Left** | Next open window (`Alt+Tab`) |
| **3-finger swipe Right** | Previous open window (`Alt+Shift+Tab`) |
| **3-finger swipe Down** | Toggle Show Desktop (`Super+M`) |
| **3-finger swipe Up** | Toggle Maximize / Restore (`Super+F`) |
| **1-finger swipe Up from bottom edge** | Open **Apps** launcher (`fuzzel`) |
| **2-finger swipe Up from bottom edge** | Toggle On-Screen Keyboard (`wvkbd`) |

---

## Building & Verifying Locally

Requires Linux with Docker (or native `mmdebstrap`, `squashfs-tools`, `xorriso`, `mtools`, `grub-efi-*`) and `qemu-system-x86` + `ovmf` for automated tests:

```bash
# Static lint (shellcheck, Python AST, XML & JSON validation)
make lint

# Build reproducible hybrid UEFI Live + Installer ISO into dist/
make build

# Automated QEMU OVMF UEFI Live ISO smoke test (2048 MB RAM)
make test-live

# Automated unattended 32 GB virtual disk install + ISO-detached UEFI boot test
make test-install
```

Outputs are written to `dist/hpos-trixie-10p000np-amd64.iso` and `dist/SHA256SUMS` (excluded from Git; distributed via GitHub Releases).

---

## Flashing & Installing to eMMC

See **[docs/FLASHING_AND_INSTALL_GUIDE.md](docs/FLASHING_AND_INSTALL_GUIDE.md)** for step-by-step instructions covering:
- SHA-256 verification & USB flashing (Rufus DD mode / BalenaEtcher / `dd`)
- HP x2 BIOS Secure Boot & Boot Menu (`Esc` → `F10` / `F9`)
- Live hardware verification (`hpos-hardware-check`)
- Guided offline installation to the internal 32 GB eMMC (`sudo hpos-install`)

---

## Project Structure

```text
.
├── config/packages.list            # Curated Debian 13 (Trixie) package manifest
├── docs/FLASHING_AND_INSTALL_GUIDE.md
├── overlay/
│   ├── etc/                        # Systemd, ZRAM, sysctl, earlyoom, udev, fonts, skel configs
│   └── usr/
│       ├── local/bin/hpos-*        # Installer, gestures, sliders, OSD, rotation & app helpers
│       └── share/                  # Desktop entries, Labwc theme, wallpaper, AnnotationMono fonts
├── scripts/
│   ├── build-iso.sh                # Containerized mmdebstrap + zstd SquashFS + dual-UEFI ISO builder
│   ├── chroot-configure.sh         # Chroot branding, services, font cache, live user setup
│   ├── test-qemu-live.sh           # QEMU OVMF UEFI live boot verification harness
│   └── test-qemu-install.sh        # QEMU end-to-end 32 GB install & installed UEFI boot test
├── Dockerfile.builder              # Clean Debian 13 (Trixie) build container
└── Makefile
```

## License

HPOS scripts and configurations are released under the [MIT License](LICENSE). Bundled `AnnotationMono` Nerd Font weights remain subject to their respective upstream font license (SIL Open Font License 1.1 / Nerd Fonts).
