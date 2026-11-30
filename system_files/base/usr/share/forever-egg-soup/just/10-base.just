# Flatpak Applications

setup-flatpaks:
  #!/usr/bin/env bash
  set -euo pipefail
  shopt -s nullglob
  flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  mapfile -t apps < <(sed -E 's/#.*$//; s/^[[:space:]]+//; s/[[:space:]]+$//' /usr/share/forever-egg-soup/flatpaks/*.flatpaks | grep -Ev '^$')
  if [[ ${#apps[@]} -gt 0 ]]; then
    flatpak install -y --noninteractive flathub "${apps[@]}"
  fi

# Homebrew Packages

setup-brew:
  #!/usr/bin/env bash
  set -euo pipefail
  brew_bin="/home/linuxbrew/.linuxbrew/bin/brew"
  if [[ ! -x "$brew_bin" ]]; then
    echo "Homebrew is not ready yet. Check systemctl status brew-setup.service." >&2
    exit 1
  fi
  mapfile -t formulas < <(sed -E 's/#.*$//; s/^[[:space:]]+//; s/[[:space:]]+$//' /usr/share/forever-egg-soup/brew/brew.packages | grep -Ev '^$')
  if [[ ${#formulas[@]} -gt 0 ]]; then
    "$brew_bin" install "${formulas[@]}"
  fi

# Rust Toolchain

setup-rust:
  #!/usr/bin/env bash
  set -euo pipefail
  export PATH="$HOME/.cargo/bin:$PATH"
  if ! command -v rustup >/dev/null 2>&1; then
    rustup-init -y --default-toolchain stable
  fi
  rustup toolchain install stable
  rustup component add rustfmt clippy rust-analyzer

# Rootless Podman Socket

setup-podman:
  systemctl --user enable --now podman.socket

# Fcitx5 Wayland Configuration

setup-fcitx5:
  #!/usr/bin/env bash
  set -euo pipefail
  if command -v kwriteconfig6 >/dev/null 2>&1; then
    kwriteconfig6 --file kwinrc --group Wayland --key 'InputMethod[$e]' /usr/share/applications/org.fcitx.Fcitx5.desktop
  fi
  echo "Log out and back in, then add Hangul in Fcitx5 Configuration."

# JetBrains Toolbox

install-jetbrains-toolbox:
  #!/usr/bin/env bash
  set -euo pipefail
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "$tmp_dir"' EXIT
  release_json="$(curl -fsSL "https://data.services.jetbrains.com/products/releases?code=TBA&latest=true&type=release")"
  tarball_url="$(jq -r '.TBA[0].downloads.linux.link' <<< "$release_json")"
  checksum_url="$(jq -r '.TBA[0].downloads.linux.checksumLink' <<< "$release_json")"
  tarball_name="$(basename "$tarball_url")"
  curl -fsSL "$tarball_url" -o "$tmp_dir/$tarball_name"
  curl -fsSL "$checksum_url" -o "$tmp_dir/toolbox.sha256"
  expected_sha="$(awk '{print $1}' "$tmp_dir/toolbox.sha256")"
  printf '%s  %s\n' "$expected_sha" "$tmp_dir/$tarball_name" | sha256sum -c -
  mkdir -p "$tmp_dir/extract"
  tar -xzf "$tmp_dir/$tarball_name" -C "$tmp_dir/extract" --strip-components=1
  install_dir="$HOME/.local/share/JetBrains/Toolbox"
  rm -rf "$install_dir"
  mkdir -p "$install_dir"
  cp -a "$tmp_dir/extract/." "$install_dir/"
  toolbox_bin="$(find "$install_dir" -maxdepth 2 -type f -name jetbrains-toolbox -perm -111 | head -n 1)"
  if [[ -z "$toolbox_bin" ]]; then
    echo "JetBrains Toolbox binary not found after extraction." >&2
    exit 1
  fi
  nohup "$toolbox_bin" >/dev/null 2>&1 &
  echo "JetBrains Toolbox started from $toolbox_bin"

# Systemd Homed User

create-homed-user username storage="luks":
  sudo homectl create "{{username}}" --storage="{{storage}}" --shell=/usr/bin/bash -G wheel,render,video
  sudo restorecon -vFR "/var/home/{{username}}"

# Verification

verify-base:
  #!/usr/bin/env bash
  set -euo pipefail
  export PATH="/usr/local/bin:/usr/bin:/usr/sbin:$PATH"
  commands=(
    bootc podman docker kubectl helm k9s nvim rustup-init node npm pnpm go
    dotnet javac php composer gcc clang distrobox just fcitx5 ntfs-3g
    homectl systemd-sysext portablectl
  )
  for cmd in "${commands[@]}"; do
    if command -v "$cmd" >/dev/null 2>&1; then
      printf "OK: %s -> %s\n" "$cmd" "$(command -v "$cmd")"
    else
      printf "MISSING: %s\n" "$cmd" >&2
      exit 1
    fi
  done
  ls -l /dev/ntsync 2>/dev/null || echo "INFO: /dev/ntsync not present in non-booted environment"
  authselect current || true
  if [[ -x "$HOME/.cargo/bin/rustup" ]]; then
    "$HOME/.cargo/bin/rustup" --version
  else
    echo "INFO: Rustup toolchain not initialized for ${USER:-$(id -un)} yet"
  fi
  if [[ -x /home/linuxbrew/.linuxbrew/bin/brew ]]; then
    /home/linuxbrew/.linuxbrew/bin/brew --version
  else
    echo "INFO: Homebrew not initialized yet"
  fi

# Full Base Onboarding

onboard-base: setup-flatpaks setup-brew setup-rust setup-podman setup-fcitx5 install-jetbrains-toolbox
