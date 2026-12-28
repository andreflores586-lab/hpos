---
name: Bug Report
about: Report a hardware, desktop, audio, touch, or installer issue on HPOS
title: "[Bug]: "
labels: bug
---

## Environment
- **Device**: HP x2 Detachable `10-p000np` (or specify model)
- **Session Type**: Live USB / Installed to eMMC
- **ISO SHA-256 (first 8 chars)**:

## What Happened
Describe what went wrong and what you expected instead.

## Steps to Reproduce
1.
2.
3.

## Diagnostic Logs (if applicable)
Paste relevant output from:
- `journalctl -b --no-pager`
- `wpctl status` (for audio/mic issues)
- `libinput debug-events --show-keycodes` (for touch/key issues)
