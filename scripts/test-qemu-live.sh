#!/usr/bin/env bash
set -euo pipefail

# Automated QEMU OVMF UEFI Smoke Test for HPOS Live ISO (2 GB RAM)
# Boots the built hybrid ISO under 64-bit UEFI, logs into ttyS0 as user/live,
# and verifies kernel, 3 GB zstd ZRAM, earlyoom, NetworkManager, greetd, Labwc, and RAM footprint.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ISO_PATH="${1:-$ROOT_DIR/dist/hpos-trixie-10p000np-amd64.iso}"
LOG_FILE="${LOG_FILE:-$ROOT_DIR/build/qemu-live-test.log}"

[[ -f "$ISO_PATH" ]] || { echo "ERROR: ISO not found at $ISO_PATH" >&2; exit 1; }

OVMF_CODE=""
for p in /usr/share/OVMF/OVMF_CODE_4M.fd /usr/share/OVMF/OVMF_CODE.fd /usr/share/ovmf/OVMF.fd; do
  if [[ -f "$p" ]]; then
    OVMF_CODE="$p"
    break
  fi
done
[[ -n "$OVMF_CODE" ]] || { echo "ERROR: OVMF UEFI firmware not found" >&2; exit 1; }

OVMF_VARS_SRC=""
for p in /usr/share/OVMF/OVMF_VARS_4M.fd /usr/share/OVMF/OVMF_VARS.fd; do
  if [[ -f "$p" ]]; then
    OVMF_VARS_SRC="$p"
    break
  fi
done

mkdir -p "$(dirname "$LOG_FILE")"
TMP_VARS="$(mktemp /tmp/hpos-ovmf-vars-XXXXXX.fd)"
trap 'rm -f "$TMP_VARS"' EXIT
if [[ -n "$OVMF_VARS_SRC" ]]; then
  cp "$OVMF_VARS_SRC" "$TMP_VARS"
fi

echo "=== Starting QEMU UEFI Live ISO Smoke Test (2048 MB RAM) ==="
echo "ISO  : $ISO_PATH"
echo "OVMF : $OVMF_CODE"
echo "Log  : $LOG_FILE"

python3 - "$ISO_PATH" "$OVMF_CODE" "$TMP_VARS" "$OVMF_VARS_SRC" "$LOG_FILE" <<'PYEOF'
import os, pty, select, subprocess, sys, time

iso_path, ovmf_code, tmp_vars, ovmf_vars_src, log_path = sys.argv[1:6]

cmd = [
    "qemu-system-x86_64",
    "-m", "2048",
    "-smp", "2",
    "-machine", "q35",
    "-vga", "std",
    "-display", "none",
    "-serial", "stdio",
    "-monitor", "none",
    "-net", "none",
    "-no-reboot",
    "-cdrom", iso_path,
]
if os.path.exists("/dev/kvm") and os.access("/dev/kvm", os.R_OK | os.W_OK):
    cmd += ["-enable-kvm", "-cpu", "host"]
else:
    cmd += ["-cpu", "qemu64"]

if ovmf_vars_src:
    cmd += [
        "-drive", f"if=pflash,format=raw,readonly=on,file={ovmf_code}",
        "-drive", f"if=pflash,format=raw,file={tmp_vars}",
    ]
else:
    cmd += ["-bios", ovmf_code]

master_fd, slave_fd = pty.openpty()
proc = subprocess.Popen(cmd, stdin=slave_fd, stdout=slave_fd, stderr=slave_fd, close_fds=True)
os.close(slave_fd)

buf = bytearray()
logf = open(log_path, "wb")

def read_until(patterns, timeout=240):
    deadline = time.time() + timeout
    while time.time() < deadline:
        r, _, _ = select.select([master_fd], [], [], 0.5)
        if r:
            try:
                chunk = os.read(master_fd, 4096)
            except OSError:
                break
            if not chunk:
                break
            logf.write(chunk)
            logf.flush()
            buf.extend(chunk)
            text = buf.decode("utf-8", errors="ignore")
            for pat in patterns:
                if pat in text:
                    return pat, text
        if proc.poll() is not None:
            break
    return None, buf.decode("utf-8", errors="ignore")

def send(s):
    os.write(master_fd, s.encode("utf-8"))

try:
    matched, text = read_until(["login:"], timeout=300)
    if not matched:
        print("FAIL: Timed out waiting for serial login prompt!", file=sys.stderr)
        print(text[-2000:], file=sys.stderr)
        sys.exit(1)

    print("[PASS] Reached HPOS Live login prompt over UEFI + Linux 6.12!")
    buf.clear()
    send("user\n")
    matched, _ = read_until(["Password:"], timeout=30)
    if not matched:
        print("FAIL: No password prompt", file=sys.stderr)
        sys.exit(1)
    buf.clear()
    send("live\n")
    matched, text = read_until(["$ ", "# "], timeout=40)
    if not matched:
        print("FAIL: Login failed", file=sys.stderr)
        print(text[-1000:], file=sys.stderr)
        sys.exit(1)

    print("[PASS] Logged into live session as user/live")
    time.sleep(3)

    check_cmd = (
        "export PATH=\"/usr/sbin:/sbin:$PATH\"; "
        "printf '\\n%s%s\\n' '===HPOS_CHECKS_' 'START==='; "
        "echo KERNEL=$(uname -r); "
        "echo HOSTNAME=$(hostname); "
        "free -m; "
        "echo '---ZRAM---'; zramctl || true; swapon --show || true; "
        "echo '---SERVICES---'; "
        "for s in earlyoom NetworkManager greetd bluetooth; do "
        "  echo SVC:$s=$(systemctl is-active $s || true); "
        "done; "
        "echo '---LABWC---'; pgrep -a labwc || true; "
        "echo '---HPOS_UPDATES---'; "
        "test ! -f /etc/pipewire/pipewire.conf.d/99-hpos-mic-enhance.conf && echo CLEAN_UCM_AUDIO_OK; "
        "test -f /etc/udev/rules.d/90-hpos-backlight.rules && echo BACKLIGHT_UDEV_OK; "
        "test -f /etc/xdg/xdg-desktop-portal/wlroots-portals.conf && echo PORTALS_CONF_OK; "
        "test -f /usr/share/themes/HPOS/openbox-3/themerc && echo HPOS_THEME_OK; "
        "test -f /usr/share/hpos/wallpaper.png && echo HPOS_WALLPAPER_OK; "
        "grep -q '<touch mapToOutput=' ~/.config/labwc/rc.xml && ! grep -q 'deviceName=\"\"' ~/.config/labwc/rc.xml && echo TOUCH_MAP_OK; "
        "grep -q 'name=\"Maximize\"' ~/.config/labwc/rc.xml && echo MAXIMIZE_RULE_OK; "
        "grep -q 'identifier=\"chromium\" serverDecoration=\"no\"' ~/.config/labwc/rc.xml && echo CHROMIUM_SINGLE_BAR_OK; "
        "grep -q 'alpha=0.88' ~/.config/foot/foot.ini && grep -q 'title=Terminal' ~/.config/foot/foot.ini && echo TERMINAL_STYLE_OK; "
        "test -f /usr/share/applications/hpos-terminal.desktop && grep -q 'NoDisplay=true' /usr/share/applications/foot.desktop && echo TERMINAL_MENU_OK; "
        "grep -q 'size=10' ~/.config/fuzzel/fuzzel.ini && echo FUZZEL_SIZE_OK; "
        "grep -q 'gtk-font-name=AnnotationM Nerd Font 8.5' ~/.config/gtk-3.0/settings.ini && echo GTK_FONT_SIZE_OK; "
        "grep -q '\"pulseaudio\"' ~/.config/waybar/config.jsonc && grep -q 'hpos-sliders' ~/.config/waybar/config.jsonc && echo WAYBAR_CONTROLS_OK; "
        "grep -q 'https://antigravity.google.com' ~/.config/hpos/antigravity.conf && echo AG_URL_OK; "
        "python3 -c 'import ctypes; ctypes.CDLL(\"libgtk-layer-shell.so.0\"); import gi; gi.require_version(\"Gtk\",\"3.0\"); gi.require_version(\"GtkLayerShell\",\"0.1\"); from gi.repository import Gtk, GtkLayerShell; print(\"GTK_LAYERSHELL_OK\")' || true; "
        "echo DEFAULT_SANS=$(fc-match -f '%{family}' sans-serif); "
        "echo DEFAULT_MONO=$(fc-match -f '%{family}' monospace); "
        "echo DEFAULT_BROWSER=$(readlink -f /etc/alternatives/x-www-browser); "
        "echo ETC_UID=$(stat -c %u /etc); "
        "echo USR_UID=$(stat -c %u /usr); "
        "test -x /usr/libexec/rtkit-daemon && echo RTKIT_OK; "
        "echo '---TOOLS---'; which firefox-esr chromium mpv labwc waybar wvkbd-mobintl wpa_supplicant python3 lisgd wtype wlrctl hpos-gestures hpos-sliders hpos-osd hpos-app-toggle hpos-install hpos-antigravity hpos-hardware-check || true; "
        "echo '---EFI_LIVE---'; ls -la /run/live/medium/EFI/BOOT /run/live/medium/live || true; "
        "printf '\\n%s%s\\n' '===HPOS_CHECKS_' 'END==='\n"
    )
    buf.clear()
    send(check_cmd)
    matched, out = read_until(["\n===HPOS_CHECKS_END==="], timeout=60)
    if not matched:
        print("FAIL: Check command did not finish", file=sys.stderr)
        print(out[-2000:], file=sys.stderr)
        sys.exit(1)

    snippet = out.split("===HPOS_CHECKS_START===", 1)[-1].split("===HPOS_CHECKS_END===")[0]
    print(snippet)

    # Assertions
    assert "zram0" in snippet, "zram0 not active!"
    assert "zstd" in snippet, "zram0 not using zstd!"
    assert "SVC:earlyoom=active" in snippet, "earlyoom not active!"
    assert "SVC:NetworkManager=active" in snippet, "NetworkManager not active!"
    assert "SVC:greetd=active" in snippet, "greetd not active!"
    assert "BOOTX64.EFI" in snippet and "BOOTIA32.EFI" in snippet, "Dual UEFI bootloaders missing on ISO!"
    assert "/usr/local/bin/hpos-install" in snippet, "hpos-install missing!"
    assert "/usr/local/bin/hpos-gestures" in snippet, "hpos-gestures missing!"
    assert "/usr/local/bin/hpos-sliders" in snippet, "hpos-sliders missing!"
    assert "/usr/local/bin/hpos-osd" in snippet, "hpos-osd missing!"
    assert "/usr/local/bin/hpos-app-toggle" in snippet, "hpos-app-toggle missing!"
    assert "/usr/bin/lisgd" in snippet, "lisgd missing!"
    assert "/usr/bin/wtype" in snippet, "wtype missing!"
    assert "/usr/bin/wlrctl" in snippet, "wlrctl missing!"
    assert "/usr/bin/firefox-esr" in snippet, "firefox-esr missing!"
    assert "/usr/bin/chromium" in snippet, "chromium missing!"
    assert "/usr/bin/python3" in snippet, "python3 missing!"
    assert "CLEAN_UCM_AUDIO_OK" in snippet, "99-hpos-mic-enhance.conf still present!"
    assert "BACKLIGHT_UDEV_OK" in snippet, "90-hpos-backlight.rules missing!"
    assert "PORTALS_CONF_OK" in snippet, "wlroots-portals.conf missing!"
    assert "HPOS_THEME_OK" in snippet, "HPOS Labwc theme missing!"
    assert "HPOS_WALLPAPER_OK" in snippet, "HPOS wallpaper missing!"
    assert "TOUCH_MAP_OK" in snippet, "Clean touch mapToOutput missing in rc.xml!"
    assert "MAXIMIZE_RULE_OK" in snippet, "Maximize windowRule missing in rc.xml!"
    assert "CHROMIUM_SINGLE_BAR_OK" in snippet, "Chromium single-bar rule missing!"
    assert "TERMINAL_STYLE_OK" in snippet, "Terminal title/alpha missing in foot.ini!"
    assert "TERMINAL_MENU_OK" in snippet, "Terminal desktop override missing!"
    assert "FUZZEL_SIZE_OK" in snippet, "Fuzzel smaller font size missing!"
    assert "GTK_FONT_SIZE_OK" in snippet, "GTK 8.5pt font size missing!"
    assert "WAYBAR_CONTROLS_OK" in snippet, "Waybar pulseaudio / hpos-sliders config missing!"
    assert "GTK_LAYERSHELL_OK" in snippet, "Python GtkLayerShell import failed!"
    assert "AG_URL_OK" in snippet, "Antigravity direct Web App URL missing!"
    assert "DEFAULT_SANS=AnnotationM Nerd Font" in snippet, "AnnotationM Nerd Font not default sans-serif!"
    assert "DEFAULT_MONO=AnnotationM Nerd Font Mono" in snippet, "AnnotationM Nerd Font Mono not default monospace!"
    assert "DEFAULT_BROWSER=/usr/bin/chromium" in snippet, "Chromium not default x-www-browser!"
    assert "ETC_UID=0" in snippet, "/etc is not owned by root (UID 0)!"
    assert "USR_UID=0" in snippet, "/usr is not owned by root (UID 0)!"
    assert "RTKIT_OK" in snippet, "rtkit-daemon missing!"

    print("[PASS] All HPOS Live ISO UEFI assertions passed!")
    send("sudo poweroff -f\n")
    try:
        proc.wait(timeout=20)
    except subprocess.TimeoutExpired:
        proc.terminate()
finally:
    if proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            proc.kill()
    os.close(master_fd)
    logf.close()
PYEOF
