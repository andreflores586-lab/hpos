SHELL := /usr/bin/env bash
ISO_NAME := hpos-trixie-10p000np-amd64.iso
ISO_PATH := dist/$(ISO_NAME)

.PHONY: deps lint build test-live test-install test clean help

help:
	@echo "HPOS Build & Verification Targets:"
	@echo "  make deps          Install host ISO build and QEMU UEFI tools (Ubuntu/Debian)"
	@echo "  make lint          Run shellcheck + XML/JSON validation on all scripts & configs"
	@echo "  make build         Build reproducible Debian 13 hybrid UEFI ISO ($(ISO_PATH))"
	@echo "  make test-live     Boot Live ISO in QEMU OVMF UEFI (2 GB RAM) and verify"
	@echo "  make test-install  Run unattended hpos-install onto 32 GB QEMU disk & boot installed OS"
	@echo "  make test          Run lint, test-live, and test-install"
	@echo "  make clean         Remove build/ and dist/ artifacts"

deps:
	sudo apt-get update
	sudo apt-get install -y --no-install-recommends \
		mmdebstrap squashfs-tools xorriso mtools dosfstools \
		grub-efi-amd64-bin grub-efi-ia32-bin qemu-system-x86 ovmf \
		shellcheck debian-archive-keyring ca-certificates

lint:
	@bash_scripts=(); py_scripts=(); \
	for f in scripts/*.sh overlay/usr/local/bin/hpos-*; do \
		if head -n 1 "$$f" | grep -q python; then py_scripts+=("$$f"); else bash_scripts+=("$$f"); fi; \
	done; \
	shellcheck -S warning "$${bash_scripts[@]}"; \
	python3 -c "import ast, sys; [ast.parse(open(p).read(), filename=p) for p in sys.argv[1:]]" "$${py_scripts[@]}"
	python3 -c "import xml.etree.ElementTree as ET, json, glob; \
		[ET.parse(f) for f in glob.glob('overlay/etc/skel/.config/labwc/*.xml')]; \
		ET.parse('overlay/etc/fonts/local.conf'); \
		json.load(open('overlay/etc/firefox/policies/policies.json')); \
		json.load(open('overlay/etc/skel/.config/waybar/config.jsonc')); \
		print('XML, JSON & Python validation PASSED')"

build:
	chmod +x scripts/*.sh overlay/usr/local/bin/hpos-* overlay/etc/skel/.config/labwc/autostart
	./scripts/build-iso.sh

test-live:
	./scripts/test-qemu-live.sh $(ISO_PATH)

test-install:
	./scripts/test-qemu-install.sh $(ISO_PATH)

test: lint test-live test-install

clean:
	rm -rf build dist
