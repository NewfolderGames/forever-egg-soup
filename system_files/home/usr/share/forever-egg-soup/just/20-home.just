# AMDGPU and ROCm Group Setup

setup-amdgpu:
  #!/usr/bin/env bash
  set -euo pipefail
  target_user="${USER:-$(id -un)}"
  if homectl inspect "$target_user" >/dev/null 2>&1; then
    sudo homectl update "$target_user" --member-of=wheel,render,video
  else
    sudo usermod -aG render,video "$target_user"
  fi
  rocminfo | head -n 40 || true

# Verification

verify-home: verify-base
  #!/usr/bin/env bash
  set -euo pipefail
  commands=(
    hyprland waybar blender unityhub rocminfo steam gamescope
    gamemoderun mangohud wine winetricks protontricks
  )
  for cmd in "${commands[@]}"; do
    if command -v "$cmd" >/dev/null 2>&1; then
      printf "OK: %s -> %s\n" "$cmd" "$(command -v "$cmd")"
    else
      printf "MISSING: %s\n" "$cmd" >&2
      exit 1
    fi
  done
  getcap /usr/bin/gamescope
  sysctl vm.max_map_count

# Full Home Onboarding

onboard-home: onboard-base setup-amdgpu
