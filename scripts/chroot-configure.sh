#!/usr/bin/env bash
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

echo "[hpos-chroot] Configuring locale, timezone, hostname, and branding..."
echo "hpos" > /etc/hostname
cat > /etc/hosts <<'EOF'
127.0.0.1 localhost
127.0.1.1 hpos
::1       localhost ip6-localhost ip6-loopback
EOF

sed -i 's/^# *en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen
locale-gen en_US.UTF-8
update-locale LANG=en_US.UTF-8

echo "Europe/Lisbon" > /etc/timezone
ln -sf /usr/share/zoneinfo/Europe/Lisbon /etc/localtime

cat > /etc/hpos-release <<'EOF'
HPOS_NAME="HPOS"
HPOS_VERSION="1.0"
HPOS_BASE="Debian 13 (Trixie)"
HPOS_TARGET="HP x2 Detachable 10-p000np (Atom x5-Z8350 / 2GB RAM / 32GB eMMC)"
EOF

cat > /etc/issue <<'EOF'
HPOS 1.0 (Debian 13 Trixie — HP x2 Detachable 10-p000np) \n \l
Live login: user / live

EOF

echo "[hpos-chroot] Normalizing ownership and permissions on HPOS overlay files..."
chown root:root /etc /etc/fonts /etc/udev /etc/udev/rules.d /etc/xdg /usr /usr/local /usr/local/bin /usr/local/share /usr/share /usr/share/applications /usr/share/themes
chown -R root:root \
  /etc/chromium.d \
  /etc/default/earlyoom \
  /etc/default/keyboard \
  /etc/environment.d \
  /etc/firefox \
  /etc/firefox-esr \
  /etc/fonts/local.conf \
  /etc/greetd \
  /etc/modprobe.d \
  /etc/skel \
  /etc/sysctl.d \
  /etc/systemd \
  /etc/udev/rules.d/90-hpos-backlight.rules \
  /etc/xdg/mimeapps.list \
  /etc/xdg/xdg-desktop-portal \
  /usr/local/bin/hpos-* \
  /usr/local/share/fonts \
  /usr/share/applications/hpos-*.desktop \
  /usr/share/hpos \
  /usr/share/themes/HPOS
chmod 755 /usr/local/bin/hpos-*
chmod 755 /etc/skel/.config/labwc/autostart

# Rebuild fontconfig cache so AnnotationMono Nerd Font is active immediately
echo "[hpos-chroot] Rebuilding fontconfig cache..."
fc-cache -f -v >/dev/null

# Set Chromium as default system web browser (Firefox ESR remains available as secondary)
if [[ -x /usr/bin/chromium ]]; then
  update-alternatives --set x-www-browser /usr/bin/chromium || true
  update-alternatives --set gnome-www-browser /usr/bin/chromium 2>/dev/null || true
fi

# Hide upstream "Foot" menu entries so the Apps launcher shows clean "Terminal"
for f in /usr/share/applications/foot.desktop /usr/share/applications/foot-server.desktop /usr/share/applications/footclient.desktop; do
  if [[ -f "$f" ]]; then
    if grep -q '^NoDisplay=' "$f"; then
      sed -i 's/^NoDisplay=.*/NoDisplay=true/' "$f"
    else
      echo 'NoDisplay=true' >> "$f"
    fi
  fi
done

# Ensure Firefox ESR picks up HPOS defaults reliably
mkdir -p /usr/lib/firefox-esr/defaults/pref
ln -sf /etc/firefox-esr/hpos.js /usr/lib/firefox-esr/defaults/pref/99-hpos.js

# Ensure Cherry Trail eMMC + graphics modules are present in initramfs
cat >> /etc/initramfs-tools/modules <<'EOF'
# HPOS HP x2 10-p000np eMMC & storage modules
mmc_block
sdhci
sdhci_pci
sdhci_acpi
ext4
EOF

# Enable core system services
systemctl enable NetworkManager.service || true
systemctl enable bluetooth.service || true
systemctl enable earlyoom.service || true
systemctl enable greetd.service || true
systemctl enable iio-sensor-proxy.service || true
systemctl enable fstrim.timer || true
systemctl enable serial-getty@ttyS0.service || true

# Prevent systemd-networkd / networking from racing NetworkManager
systemctl disable systemd-networkd.service 2>/dev/null || true
systemctl disable networking.service 2>/dev/null || true

# Ensure PipeWire & WirePlumber user services are enabled for all users
mkdir -p /etc/systemd/user/default.target.wants /etc/systemd/user/sockets.target.wants
for unit in pipewire.socket pipewire-pulse.socket; do
  if [[ -f "/usr/lib/systemd/user/$unit" ]]; then
    ln -sf "/usr/lib/systemd/user/$unit" "/etc/systemd/user/sockets.target.wants/$unit"
  fi
done
if [[ -f /usr/lib/systemd/user/wireplumber.service ]]; then
  ln -sf /usr/lib/systemd/user/wireplumber.service /etc/systemd/user/default.target.wants/wireplumber.service
fi

# Provision deterministic live user (user / live) directly so greetd and tty login
# never depend on optional live-config user-setup hooks.
echo "[hpos-chroot] Provisioning live user account (user / live)..."
if ! id -u user >/dev/null 2>&1; then
  useradd -m -s /bin/bash -c "HPOS Live User" \
    -G sudo,audio,video,input,plugdev,netdev,bluetooth,render user
fi
printf 'user:live\n' | chpasswd
cat > /etc/sudoers.d/99-hpos-live <<'EOF'
user ALL=(ALL:ALL) NOPASSWD: ALL
EOF
chmod 440 /etc/sudoers.d/99-hpos-live
chown root:root /etc/sudoers.d/99-hpos-live
mkdir -p /home/user/.config /home/user/.local
cp -rn /etc/skel/.config/. /home/user/.config/ || true
cp -rn /etc/skel/.local/. /home/user/.local/ || true
chown -R user:user /home/user

# Configure live-config defaults (without overwriting our greetd/user setup)
mkdir -p /etc/live/config.conf.d
cat > /etc/live/config.conf.d/10-hpos.conf <<'EOF'
LIVE_HOSTNAME="hpos-live"
LIVE_USERNAME="user"
LIVE_USER_FULLNAME="HPOS Live User"
LIVE_KEYBOARD_LAYOUTS="pt"
LIVE_TIMEZONE="Europe/Lisbon"
EOF
echo 'LIVE_NOCOMPONENTS="user-setup,sudo,sysvinit,gdm3,kdm,lightdm,lxdm,nodm,sddm,slim,xinit"' > /etc/live/config.conf.d/20-hpos-nocomponents.conf

echo "[hpos-chroot] Rebuilding initramfs for all installed kernels..."
update-initramfs -u -k all

echo "[hpos-chroot] Cleaning apt caches and temporary files..."
apt-get clean
rm -rf /var/cache/apt/archives/*.deb /var/cache/apt/archives/partial/* /var/lib/apt/lists/* /tmp/* /var/tmp/*
