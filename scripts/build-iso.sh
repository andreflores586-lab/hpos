#!/usr/bin/env bash
set -euo pipefail

# HPOS Reproducible Hybrid UEFI Live+Install ISO Builder
# Automatically delegates to a clean Debian 13 (Trixie) Docker container when
# run as non-root without /etc/subuid mapping, ensuring 100% exact UIDs/setuid
# bits and zero host-distro drift.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-$ROOT_DIR/build}"
OUT_DIR="${OUT_DIR:-$ROOT_DIR/dist}"
ISO_NAME="${ISO_NAME:-hpos-trixie-10p000np-amd64.iso}"
ISO_LABEL="HPOS_LIVE"
DEBIAN_SUITE="${DEBIAN_SUITE:-trixie}"
DEBIAN_MIRROR="${DEBIAN_MIRROR:-https://deb.debian.org/debian}"

if [[ "$EUID" -ne 0 && "${HPOS_IN_DOCKER:-0}" -ne 1 ]]; then
  if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    echo "=== Delegating ISO build to clean Debian 13 (Trixie) Docker builder ==="
    docker build -q -t hpos-builder:trixie -f "$ROOT_DIR/Dockerfile.builder" "$ROOT_DIR" >/dev/null
    exec docker run --rm \
      --privileged \
      -e HPOS_IN_DOCKER=1 \
      -e HOST_UID="$(id -u)" \
      -e HOST_GID="$(id -g)" \
      -e ISO_NAME="$ISO_NAME" \
      -e DEBIAN_SUITE="$DEBIAN_SUITE" \
      -e DEBIAN_MIRROR="$DEBIAN_MIRROR" \
      -v "$ROOT_DIR:/work" \
      hpos-builder:trixie \
      /work/scripts/build-iso.sh
  else
    echo "ERROR: Must run as root or with Docker available." >&2
    exit 1
  fi
fi

for cmd in mmdebstrap mksquashfs grub-mkstandalone mkfs.vfat mmd mcopy xorriso; do
  command -v "$cmd" >/dev/null 2>&1 || {
    echo "ERROR: Missing required build tool '$cmd'." >&2
    exit 1
  }
done

WORK_ROOTFS="/tmp/hpos-rootfs"
cleanup() {
  rm -rf "$WORK_ROOTFS"
  if [[ -n "${HOST_UID:-}" && -n "${HOST_GID:-}" ]]; then
    chown -R "${HOST_UID}:${HOST_GID}" "$BUILD_DIR" "$OUT_DIR" 2>/dev/null || true
  fi
}
trap cleanup EXIT

rm -rf "$WORK_ROOTFS" "$BUILD_DIR/iso" "$BUILD_DIR/efi"
mkdir -p "$BUILD_DIR/iso/live" "$BUILD_DIR/iso/boot/grub" "$BUILD_DIR/iso/EFI/BOOT" "$BUILD_DIR/efi" "$OUT_DIR"

PKGS="$(grep -vE '^\s*(#|$)' "$ROOT_DIR/config/packages.list" | paste -sd ',' -)"
echo "=== [1/5] Bootstrapping Debian $DEBIAN_SUITE (amd64) via mmdebstrap ==="

mmdebstrap \
  --mode=root \
  --variant=minbase \
  --architectures=amd64 \
  --components="main,contrib,non-free,non-free-firmware" \
  --aptopt='Apt::Install-Recommends "false"' \
  --aptopt='Apt::Install-Suggests "false"' \
  --dpkgopt='force-unsafe-io' \
  --include="$PKGS" \
  --customize-hook="copy-in $ROOT_DIR/overlay/etc /" \
  --customize-hook="copy-in $ROOT_DIR/overlay/usr /" \
  --customize-hook="copy-in $ROOT_DIR/scripts/chroot-configure.sh /tmp" \
  --customize-hook='chmod 755 "$1/tmp/chroot-configure.sh" && chroot "$1" /tmp/chroot-configure.sh && rm -f "$1/tmp/chroot-configure.sh"' \
  "$DEBIAN_SUITE" \
  "$WORK_ROOTFS" \
  "$DEBIAN_MIRROR"

echo "=== [2/5] Extracting kernel/initrd and building zstd squashfs ==="
cp -L "$WORK_ROOTFS"/boot/vmlinuz-* "$BUILD_DIR/iso/live/vmlinuz"
cp -L "$WORK_ROOTFS"/boot/initrd.img-* "$BUILD_DIR/iso/live/initrd.img"

mksquashfs "$WORK_ROOTFS" "$BUILD_DIR/iso/live/filesystem.squashfs" \
  -noappend \
  -comp zstd \
  -Xcompression-level 15 \
  -processors "$(nproc)"

ls -lh "$BUILD_DIR/iso/live/vmlinuz" "$BUILD_DIR/iso/live/initrd.img" "$BUILD_DIR/iso/live/filesystem.squashfs"

echo "=== [3/5] Writing GRUB config & Dual UEFI Bootloaders (64-bit + 32-bit EFI) ==="
cat > "$BUILD_DIR/iso/boot/grub/grub.cfg" <<'EOF'
set default=0
set timeout=5

menuentry "HPOS Live Desktop (HP x2 Detachable 10-p000np)" {
    linux /live/vmlinuz boot=live components quiet console=ttyS0,115200n8 console=tty0 locales=en_US.UTF-8 keyboard-layouts=pt timezone=Europe/Lisbon
    initrd /live/initrd.img
}

menuentry "HPOS Live (Verbose / Serial Console Debug)" {
    linux /live/vmlinuz boot=live components console=ttyS0,115200n8 console=tty0 locales=en_US.UTF-8 keyboard-layouts=pt timezone=Europe/Lisbon
    initrd /live/initrd.img
}

menuentry "HPOS Live (Safe Graphics — nomodeset)" {
    linux /live/vmlinuz boot=live components nomodeset console=ttyS0,115200n8 console=tty0 locales=en_US.UTF-8 keyboard-layouts=pt timezone=Europe/Lisbon
    initrd /live/initrd.img
}
EOF

cat > "$BUILD_DIR/efi/grub-early.cfg" <<EOF
search --no-floppy --set=root --label $ISO_LABEL
configfile (\$root)/boot/grub/grub.cfg
EOF

grub-mkstandalone \
  --format=x86_64-efi \
  --output="$BUILD_DIR/iso/EFI/BOOT/BOOTX64.EFI" \
  --locales="" \
  --fonts="" \
  "boot/grub/grub.cfg=$BUILD_DIR/efi/grub-early.cfg"

grub-mkstandalone \
  --format=i386-efi \
  --output="$BUILD_DIR/iso/EFI/BOOT/BOOTIA32.EFI" \
  --locales="" \
  --fonts="" \
  "boot/grub/grub.cfg=$BUILD_DIR/efi/grub-early.cfg"

echo "=== [4/5] Packing 16 MiB FAT16 EFI System Partition image (efiboot.img) ==="
dd if=/dev/zero of="$BUILD_DIR/efi/efiboot.img" bs=1M count=16 status=none
mkfs.vfat -F 16 -n HPOS_EFI "$BUILD_DIR/efi/efiboot.img" >/dev/null
mmd -i "$BUILD_DIR/efi/efiboot.img" ::/EFI ::/EFI/BOOT
mcopy -i "$BUILD_DIR/efi/efiboot.img" "$BUILD_DIR/iso/EFI/BOOT/BOOTX64.EFI" ::/EFI/BOOT/BOOTX64.EFI
mcopy -i "$BUILD_DIR/efi/efiboot.img" "$BUILD_DIR/iso/EFI/BOOT/BOOTIA32.EFI" ::/EFI/BOOT/BOOTIA32.EFI

echo "=== [5/5] Creating Hybrid UEFI ISO ($OUT_DIR/$ISO_NAME) ==="
xorriso -as mkisofs \
  -iso-level 3 \
  -full-iso9660-filenames \
  -volid "$ISO_LABEL" \
  -eltorito-alt-boot \
  -e --interval:appended_partition_2:all:: \
  -no-emul-boot \
  -isohybrid-gpt-basdat \
  -append_partition 2 0xef "$BUILD_DIR/efi/efiboot.img" \
  -output "$OUT_DIR/$ISO_NAME" \
  "$BUILD_DIR/iso"

(cd "$OUT_DIR" && sha256sum "$ISO_NAME" > SHA256SUMS)
echo "=== Build complete ==="
ls -lh "$OUT_DIR/$ISO_NAME" "$OUT_DIR/SHA256SUMS"
cat "$OUT_DIR/SHA256SUMS"
