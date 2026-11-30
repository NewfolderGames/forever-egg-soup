#!/usr/bin/env bash
set -euo pipefail

# Package Extraction
mapfile -t packages < <(sed -E 's/#.*$//; s/^[[:space:]]+//; s/[[:space:]]+$//' "$@" | grep -Ev '^$')

if [[ ${#packages[@]} -eq 0 ]]; then
  exit 0
fi

# Package Installation
dnf5 install -y "${packages[@]}"
