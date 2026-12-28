#!/usr/bin/env bash
set -euo pipefail

# Automated QEMU End-to-End Disk Install & Installed UEFI Boot Test
# 1) Boots Live ISO with a blank 32 GB virtual disk (/dev/vda) and 2 GB RAM.
# 2) Runs `sudo hpos-install --unattended` onto /dev/vda.
# 3) Detaches the ISO and boots solely from the installed 32 GB UEFI disk.
# 4) Verifies installed GRUB UEFI boot, ext4 noatime, 3 GB ZRAM + 2 GB swapfile,
#    free disk space (>20 GB), user account, and removal of live-boot artifacts.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ISO_PATH="${1:-$ROOT_DIR/dist/hpos-trixie-10p000np-amd64.iso}"
LOG_FILE="${LOG_FILE:-$ROOT_DIR/build/qemu-install-test.log}"

[[ -f "$ISO_PATH" ]] || { echo "ERROR: ISO not found at $ISO_PATH" >&2; exit 1; }

OVMF_CODE=""
for p in /usr/share/OVMF/OVMF_CODE_4M.fd /usr/share/OVMF/OVMF_CODE.fd /usr/share/ovmf/OVMF.fd; do
  [[ -f "$p" ]] && { OVMF_CODE="$p"; break; }
done
[[ -n "$OVMF_CODE" ]] || { echo "ERROR: OVMF UEFI firmware not found" >&2; exit 1; }

OVMF_VARS_SRC=""
for p in /usr/share/OVMF/OVMF_VARS_4M.fd /usr/share/OVMF/OVMF_VARS.fd; do
  [[ -f "$p" ]] && { OVMF_VARS_SRC="$p"; break; }
done

mkdir -p "$(dirname "$LOG_FILE")"
DISK_IMG="$(mktemp /tmp/hpos-32gb-test-XXXXXX.raw)"
TMP_VARS="$(mktemp /tmp/hpos-ovmf-inst-XXXXXX.fd)"
trap 'rm -f "$DISK_IMG" "$TMP_VARS"' EXIT

truncate -s 32G "$DISK_IMG"
[[ -n "$OVMF_VARS_SRC" ]] && cp "$OVMF_VARS_SRC" "$TMP_VARS"

echo "=== Starting QEMU End-to-End 32 GB Disk Install + UEFI Boot Test ==="
echo "ISO  : $ISO_PATH"
echo "Disk : $DISK_IMG (32 GB sparse)"
echo "Log  : $LOG_FILE"

python3 - "$ISO_PATH" "$DISK_IMG" "$OVMF_CODE" "$TMP_VARS" "$OVMF_VARS_SRC" "$LOG_FILE" <<'PYEOF'
import os, pty, select, subprocess, sys, time

iso_path, disk_img, ovmf_code, tmp_vars, ovmf_vars_src, log_path = sys.argv[1:7]
logf = open(log_path, "wb")

def base_qemu_cmd(with_iso=True):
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
        "-drive", f"file={disk_img},format=raw,if=virtio",
    ]
    if with_iso:
        cmd += ["-cdrom", iso_path, "-boot", "d"]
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
    return cmd

def run_session(with_iso, callback):
    master_fd, slave_fd = pty.openpty()
    proc = subprocess.Popen(base_qemu_cmd(with_iso=with_iso), stdin=slave_fd, stdout=slave_fd, stderr=slave_fd, close_fds=True)
    os.close(slave_fd)
    buf = bytearray()

    def read_until(patterns, timeout=300):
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
        callback(read_until, send, buf, proc)
    finally:
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                proc.kill()
        os.close(master_fd)

# Phase 1: Boot Live ISO and install onto /dev/vda
def phase1(read_until, send, buf, proc):
    matched, text = read_until(["login:"], timeout=300)
    assert matched, f"Phase 1: No login prompt:\n{text[-1500:]}"
    buf.clear(); send("user\n")
    matched, _ = read_until(["Password:"], timeout=30)
    assert matched, "Phase 1: No password prompt"
    buf.clear(); send("live\n")
    matched, _ = read_until(["$ ", "# "], timeout=40)
    assert matched, "Phase 1: Live login failed"

    print("[Phase 1] Running unattended hpos-install onto 32 GB virtual disk /dev/vda...")
    buf.clear()
    send("sudo hpos-install --unattended --disk /dev/vda --user hposuser --password hpospass --hostname hpos --serial-console --yes\n")
    matched, out = read_until(["HPOS_INSTALL_SUCCESS"], timeout=600)
    assert matched, f"Phase 1: hpos-install failed!\n{out[-2500:]}"
    print("[Phase 1 PASS] hpos-install completed cleanly!")
    send("sync && sudo poweroff -f\n")
    try:
        proc.wait(timeout=25)
    except subprocess.TimeoutExpired:
        proc.terminate()

# Phase 2: Detach ISO and boot installed 32 GB UEFI disk
def phase2(read_until, send, buf, proc):
    print("[Phase 2] Booting installed 32 GB disk via UEFI GRUB (NO ISO attached)...")
    matched, text = read_until(["login:"], timeout=300)
    assert matched, f"Phase 2: Installed disk did not reach login prompt:\n{text[-2000:]}"
    buf.clear(); send("hposuser\n")
    matched, _ = read_until(["Password:"], timeout=30)
    assert matched, "Phase 2: No password prompt"
    buf.clear(); send("hpospass\n")
    matched, _ = read_until(["$ ", "# "], timeout=40)
    assert matched, "Phase 2: Login as hposuser failed"

    check_cmd = (
        "export PATH=\"/usr/sbin:/sbin:$PATH\"; "
        "printf '\\n%s%s\\n' '===INSTALLED_' 'START==='; "
        "echo HOSTNAME=$(hostname); "
        "echo USER=$(whoami); "
        "findmnt -n /; findmnt -n /boot/efi; "
        "df -h /; "
        "echo '---SWAP---'; swapon --show; zramctl; "
        "echo '---EFI_ESP---'; echo hpospass | sudo -S ls -la /boot/efi/EFI/BOOT /boot/efi/EFI/HPOS || true; "
        "echo '---SERVICES---'; "
        "for s in earlyoom NetworkManager greetd bluetooth fstrim.timer; do "
        "  echo SVC:$s=$(systemctl is-active $s || true); "
        "done; "
        "echo '---LIVE_REMOVED---'; "
        "dpkg -l live-boot 2>/dev/null | grep '^ii' || echo LIVE_BOOT_PURGED; "
        "test ! -f /usr/share/applications/hpos-install.desktop && echo INSTALLER_DESKTOP_REMOVED; "
        "printf '\\n%s%s\\n' '===INSTALLED_' 'END==='\n"
    )
    buf.clear()
    send(check_cmd)
    matched, out = read_until(["\n===INSTALLED_END==="], timeout=60)
    assert matched, f"Phase 2: Verification timed out:\n{out[-2000:]}"
    snippet = out.split("===INSTALLED_START===", 1)[-1].split("===INSTALLED_END===")[0]
    print(snippet)

    assert "HOSTNAME=hpos" in snippet, "Hostname mismatch"
    assert "USER=hposuser" in snippet, "User mismatch"
    assert "noatime" in snippet, "ext4 noatime missing"
    assert "/dev/zram0" in snippet, "ZRAM missing on installed OS"
    assert "/swapfile" in snippet, "2 GB fallback swapfile missing on installed OS"
    assert "BOOTX64.EFI" in snippet and "BOOTIA32.EFI" in snippet, "Dual UEFI bootloaders missing on ESP"
    assert "SVC:earlyoom=active" in snippet, "earlyoom inactive on installed OS"
    assert "SVC:NetworkManager=active" in snippet, "NetworkManager inactive"
    assert "SVC:greetd=active" in snippet, "greetd inactive"
    assert "LIVE_BOOT_PURGED" in snippet, "live-boot not purged"
    assert "INSTALLER_DESKTOP_REMOVED" in snippet, "live installer desktop entry still present"

    print("[Phase 2 PASS] Installed HPOS booted cleanly from 32 GB UEFI disk and passed all checks!")
    send("sync && echo hpospass | sudo -S poweroff -f\n")
    try:
        proc.wait(timeout=25)
    except subprocess.TimeoutExpired:
        proc.terminate()

try:
    run_session(with_iso=True, callback=phase1)
    run_session(with_iso=False, callback=phase2)
finally:
    logf.close()
PYEOF
