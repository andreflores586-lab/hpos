# HPOS Flashing & Installation Guide — HP x2 Detachable `10-p000np`

This guide walks you through flashing **HPOS** (`hpos-trixie-10p000np-amd64.iso`) onto a USB drive, testing all hardware live on your HP x2 Detachable `10-p000np`, and permanently installing it onto the internal 32 GB eMMC.

---

## 1. Verify the Download

Before flashing, verify the ISO checksum against `SHA256SUMS`:

- **Linux / macOS**:
  ```bash
  sha256sum -c SHA256SUMS
  ```
- **Windows (PowerShell)**:
  ```powershell
  Get-FileHash .\hpos-trixie-10p000np-amd64.iso -Algorithm SHA256
  ```

---

## 2. Flash the ISO to a USB Stick (4 GB or larger)

- **Windows (Rufus — Recommended)**:
  1. Select `hpos-trixie-10p000np-amd64.iso`.
  2. Partition scheme: **GPT**, Target system: **UEFI (non CSM)**.
  3. When Rufus asks for write mode, choose **Write in DD Image mode** (important for reliable UEFI boot on HP x2 tablets).
- **Windows / macOS / Linux (BalenaEtcher)**: Select the ISO and target USB drive and flash.
- **Linux (`dd`)**:
  ```bash
  sudo dd if=hpos-trixie-10p000np-amd64.iso of=/dev/sdX bs=4M status=progress oflag=sync
  ```
  *(Replace `/dev/sdX` with your USB drive, NOT a partition like `/dev/sdX1`.)*

---

## 3. Boot Your HP x2 `10-p000np` from USB

1. Attach the keyboard dock and plug in the USB stick (full-size USB-A or USB-C adapter).
2. Power on and immediately press **Esc** repeatedly until the **HP Startup Menu** appears.
3. **Disable Secure Boot (one-time step)**:
   - Press **F10** to open BIOS Setup.
   - Go to **System Configuration → Boot Options**.
   - Set **Secure Boot** to **Disabled**.
   - Press **F10** to Save and Exit.
4. Immediately press **Esc** again, then press **F9 (Boot Device Options)** and select your **USB Hard Drive / UEFI USB** entry.
5. In the HPOS GRUB menu, press Enter on **HPOS Live Desktop (HP x2 Detachable 10-p000np)**.

> **Live Credentials (if ever prompted):** Username `user`, Password `live`.

---

## 4. Test All Hardware in the Live Desktop (Before Wiping eMMC)

HPOS boots directly into the **Labwc Wayland** touch desktop without touching Windows or your internal 32 GB eMMC.

1. Tap **`WiFi`** in the top bar (or open terminal `>_` and run `nmtui`) to connect to Wi-Fi (Intel 3165).
2. Open **Hardware Check** from the `Pwr` menu (or run `hpos-hardware-check` in terminal `>_`) to verify:
   - **Speakers & Microphone**: Run interactive tests `1` (speaker chime) and `2` (3-second mic record & playback). If speakers are silent, run `hpos-audio-fix` (or select **Fix Audio (RT5640)** from the `Pwr` menu).
   - **Camera**: Run test `3` to open a live webcam preview (`mpv av://v4l2:/dev/video0`).
   - **Touchscreen & On-Screen Keyboard**: Tap **`KB`** in the top bar (or press `Super+K`) to toggle the `wvkbd` touch keyboard.
   - **Screen Rotation**: Tap **`Rot`** in the top bar to rotate manually, or right-click **`Rot`** to lock/unlock automatic accelerometer rotation. Touch and stylus input rotate automatically with the screen.
   - **Touchscreen Gestures**: Swipe with 3 fingers left/right to switch open windows, 3 fingers down to show desktop, 3 fingers up to toggle maximize, or swipe up from the bottom edge (1 finger = Apps menu, 2 fingers = On-Screen Keyboard).
   - **Antigravity & Browsing**: Tap **`AG`** to open Google AI Antigravity directly (`https://antigravity.google.com`), and **`Web`** to open **Chromium** (default browser). **Firefox ESR** is also included in the `Apps` menu for DRM/streaming sites.

---

## 5. Permanently Install HPOS to the 32 GB eMMC

Once you are happy with the live test:

1. Tap the orange **`Install`** button in the top bar (or run `sudo hpos-install` in **Terminal**).
2. Select your internal **32 GB eMMC** disk (typically `/dev/mmcblk0` — note that any inserted microSD card will appear as `/dev/mmcblk1`, so double-check the size/model before confirming).
3. Enter your desired **username**, **password**, and **hostname** (default `hpos`).
4. Choose whether you want automatic desktop login or the `tuigreet` password screen.
5. Confirm the final wipe prompt. Installation takes ~2–4 minutes offline and automatically sets up:
   - 512 MiB FAT32 EFI System Partition with **both** `BOOTX64.EFI` and `BOOTIA32.EFI` GRUB bootloaders.
   - `ext4` root partition (`noatime,commit=60`, weekly `fstrim.timer`).
   - **3 GB (`ram * 1.5`) `zstd` ZRAM** (priority 100) + **2 GB fallback `/swapfile`** (priority 10) + `earlyoom`.
   - Portuguese (`pt`) keyboard layout, `Europe/Lisbon` timezone, and **AnnotationMono Nerd Font** system-wide.
6. When prompted, reboot and remove the USB drive.

---

## 6. Everyday Tips for 2 GB RAM + 32 GB eMMC

- **Touchscreen Gestures (macOS / Android style — auto-follows screen rotation)**:
  - **3-finger swipe Left** — Next open window
  - **3-finger swipe Right** — Previous open window
  - **3-finger swipe Down** — Toggle Show Desktop
  - **3-finger swipe Up** — Toggle Maximize / Restore window
  - **1-finger swipe Up from Bottom Edge** — Open Apps Launcher
  - **2-finger swipe Up from Bottom Edge** — Toggle On-Screen Keyboard
- **Customize the Antigravity Web App URL**: Edit `~/.config/hpos/antigravity.conf` (defaults to `https://antigravity.google.com`).
- **Netflix / Prime Video / Disney+ (DRM)**: Open **Firefox ESR** (`Super + Shift + B` or via `Apps`) → Settings → search **DRM** → make sure **"Play DRM-controlled content"** is checked (Firefox automatically downloads Google's Widevine CDM on first use).
- **Smooth Video Streaming**: For YouTube or Twitch with minimal RAM/CPU usage, run `mpv <video-url>` from Terminal — HPOS pre-configures `mpv` + `yt-dlp` for hardware-accelerated **720p H.264 VA-API** on Intel HD 400.
- **Keyboard Shortcuts**:
  - `Super + Space` — App Launcher
  - `Super + Return` — Terminal
  - `Super + A` — Google AI Antigravity Web App
  - `Super + B` — Chromium Browser (Default)
  - `Super + Shift + B` — Firefox ESR (Secondary / DRM)
  - `Super + K` — Toggle On-Screen Keyboard
  - `Super + R` — Rotate Screen
  - `Super + F` — Toggle Maximize Window (new windows open maximized by default)
  - `Super + M` — Toggle Show Desktop
  - `Super + L` — Lock Screen
  - `Super + Q` / `Alt + F4` — Close Window
- **Lid-Close & Power Quirk**: Because the HP x2 `10-p0XX` BIOS lacks S3 deep sleep and can misbehave on lid-suspend/hibernation, HPOS disables hibernation and locks/blanks the screen on lid close by default. You can manually enter `s2idle` suspend anytime via the `Pwr` menu.
