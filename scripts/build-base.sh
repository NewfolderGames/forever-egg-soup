#!/usr/bin/env bash
set -euo pipefail

# RPM Fusion Free and Codecs
fedora_version="$(rpm -E %fedora)"
dnf5 install -y "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${fedora_version}.noarch.rpm"
dnf5 install -y --allowerasing mesa-va-drivers-freeworld ffmpeg libavcodec-freeworld

# Base Packages
/tmp/build/scripts/install-packages.sh /tmp/build/packages/base.packages

# Systemd Homed Authentication
authselect select local with-systemd-homed --force --nobackup

# Systemd Services
systemctl enable \
  systemd-homed.service \
  systemd-homed-activate.service \
  systemd-sysext.service \
  brew-setup.service \
  brew-update.timer \
  brew-upgrade.timer
systemctl --global enable podman.socket

# Cleanup
dnf5 clean all
rm -rf /var/cache/libdnf5 /var/cache/dnf /var/cache/ccache /var/cache/ldconfig/aux-cache /var/lib/dnf/repos /var/lib/authselect/backups /var/log/dnf* /run/dnf /run/httpd
find /tmp -mindepth 1 -maxdepth 1 ! -name build -exec rm -rf {} +
