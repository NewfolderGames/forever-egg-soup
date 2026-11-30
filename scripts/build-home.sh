#!/usr/bin/env bash
set -euo pipefail

# RPM Fusion Nonfree
fedora_version="$(rpm -E %fedora)"
dnf5 install -y "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${fedora_version}.noarch.rpm"

# Home Packages
/tmp/build/scripts/install-packages.sh /tmp/build/packages/home.packages /tmp/build/packages/home-rpmfusion.packages

# Hyprland COPR
curl -fsSL "https://copr.fedorainfracloud.org/coprs/lionheartp/Hyprland/repo/fedora-${fedora_version}/lionheartp-Hyprland-fedora-${fedora_version}.repo" -o /etc/yum.repos.d/copr-lionheartp-hyprland.repo
/tmp/build/scripts/install-packages.sh /tmp/build/packages/home-hyprland.packages
rm -f /etc/yum.repos.d/copr-lionheartp-hyprland.repo

# Unity Hub
cp /tmp/build/repos/unityhub.repo /etc/yum.repos.d/unityhub.repo
dnf5 install -y unityhub
rm -f /etc/yum.repos.d/unityhub.repo
if [[ -d /var/opt/unityhub && ! -L /var/opt/unityhub ]]; then
  mkdir -p /usr/lib/opt
  mv /var/opt/unityhub /usr/lib/opt/unityhub
fi
if [[ ! -d /usr/lib/opt/unityhub ]]; then
  rm -f /usr/lib/tmpfiles.d/unityhub.conf
fi

# Gamescope Capabilities
setcap 'cap_sys_nice=eip' /usr/bin/gamescope

# Cleanup
dnf5 clean all
rm -rf /var/cache/libdnf5 /var/cache/dnf /var/cache/ldconfig/aux-cache /var/lib/dnf/repos /var/log/dnf* /run/dnf /run/httpd /run/setrans
find /tmp -mindepth 1 -maxdepth 1 ! -name build -exec rm -rf {} +
