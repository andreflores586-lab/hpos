# Contributing to HPOS

Thank you for contributing to **HPOS**! Because HPOS targets a constrained 2 GB RAM / 32 GB eMMC 2-in-1 tablet (`HP x2 Detachable 10-p000np`), keep changes lean, reproducible, and verified.

## Repository Layout

- `config/packages.list` — Curated Debian 13 (Trixie) package list installed with `--no-install-recommends`.
- `overlay/etc/` — System-level configuration (`zram`, `sysctl`, `earlyoom`, `udev`, `modprobe`, `fonts`, `xdg`, `skel`).
- `overlay/usr/local/bin/hpos-*` — HPOS runtime helpers (shell and Python).
- `overlay/usr/share/` — Desktop entries, Labwc theme, wallpaper, and bundled font weights.
- `scripts/` — ISO build script (`build-iso.sh`), chroot setup (`chroot-configure.sh`), and QEMU UEFI test harnesses.

## Local Workflow

1. Make your edits under `overlay/`, `config/`, or `scripts/`.
2. Run static lint checks before building:
   ```bash
   make lint
   ```
3. Build the hybrid Live + Installer ISO (runs cleanly inside Docker via `Dockerfile.builder`):
   ```bash
   make build
   ```
4. Verify in QEMU UEFI (2048 MB RAM) before opening a pull request:
   ```bash
   make test-live
   make test-install   # required when modifying hpos-install, GRUB, or partitioning
   ```

## Guidelines

- **2 GB RAM / 32 GB eMMC discipline**: Avoid heavy background daemons or unnecessary `--install-recommends` bloat.
- **No generated binaries in Git**: Never commit `build/`, `dist/`, or `.iso` files — attach built ISOs to GitHub Releases instead.
- **Shell & Python quality**: All shell scripts must pass `shellcheck -S warning`; all XML/JSON/Python files must pass `make lint`.
