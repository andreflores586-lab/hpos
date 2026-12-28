FROM debian:trixie-slim

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    mmdebstrap \
    squashfs-tools \
    xorriso \
    mtools \
    dosfstools \
    grub-efi-amd64-bin \
    grub-efi-ia32-bin \
    grub-common \
    ca-certificates \
    debian-archive-keyring \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /work
