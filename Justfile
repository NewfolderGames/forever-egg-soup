# Variables
registry := env("REGISTRY", "")
image_prefix := env("IMAGE_PREFIX", "forever-egg-soup")
fedora_version := env("FEDORA_VERSION", "45")
tag := env("TAG", fedora_version)
bib_image := "quay.io/centos-bootc/bootc-image-builder:latest"

# Default

default:
  @just --justfile "{{justfile()}}" --list

# Image Builds

build-base:
  podman build --pull=newer \
    --build-arg "FEDORA_VERSION={{fedora_version}}" \
    -f Containerfile.base \
    -t "localhost/{{image_prefix}}-base:{{tag}}" \
    .

build-home: build-base
  podman build \
    --build-arg "BASE_IMAGE=localhost/{{image_prefix}}-base:{{tag}}" \
    -f Containerfile.home \
    -t "localhost/{{image_prefix}}-home:{{tag}}" \
    .

build variant="home":
  #!/usr/bin/env bash
  set -euo pipefail
  case "{{variant}}" in
    base)
      just --justfile "{{justfile()}}" fedora_version="{{fedora_version}}" image_prefix="{{image_prefix}}" tag="{{tag}}" build-base
      ;;
    home)
      just --justfile "{{justfile()}}" fedora_version="{{fedora_version}}" image_prefix="{{image_prefix}}" tag="{{tag}}" build-home
      ;;
    *)
      echo "Unknown variant: {{variant}} (expected base or home)" >&2
      exit 1
      ;;
  esac

build-all: build-base build-home

# Image Verification

lint variant="home":
  podman run --rm "localhost/{{image_prefix}}-{{variant}}:{{tag}}" bootc container lint

check-packages variant="home":
  #!/usr/bin/env bash
  set -euo pipefail
  if [[ "{{variant}}" != "base" && "{{variant}}" != "home" ]]; then
    echo "Unknown variant: {{variant}} (expected base or home)" >&2
    exit 1
  fi
  podman run --rm -e "TARGET_VARIANT={{variant}}" "localhost/{{image_prefix}}-{{variant}}:{{tag}}" bash -euo pipefail -c '
    export PATH="/usr/local/bin:/usr/bin:/usr/sbin:$PATH"
    base_cmds=(
      bootc podman docker kubectl helm k9s nvim rustup-init node npm pnpm go
      dotnet javac php composer gcc clang distrobox just fcitx5 ntfs-3g
      homectl systemd-sysext portablectl egg-just
    )
    for cmd in "${base_cmds[@]}"; do
      command -v "$cmd" >/dev/null 2>&1 || { echo "Missing base command: $cmd" >&2; exit 1; }
    done
    test -f /usr/share/homebrew.tar.zst
    pkg-config --exists fontconfig
    test -f /usr/lib/environment.d/50-fcitx5.conf
    test -f /usr/lib/modules-load.d/ntsync.conf
    test -f /usr/lib/udev/rules.d/60-ntsync.rules
    authselect current | grep -q "with-systemd-homed"
    for unit in \
      systemd-homed.service \
      systemd-homed-activate.service \
      systemd-sysext.service \
      brew-setup.service \
      brew-update.timer \
      brew-upgrade.timer
    do
      systemctl is-enabled "$unit" >/dev/null
    done
    egg-just --list >/dev/null
    egg-just verify-base >/dev/null
    if [[ "$TARGET_VARIANT" == "home" ]]; then
      home_cmds=(
        hyprland waybar unityhub steam gamescope
        gamemoderun mangohud wine winetricks protontricks
      )
      for cmd in "${home_cmds[@]}"; do
        command -v "$cmd" >/dev/null 2>&1 || { echo "Missing home command: $cmd" >&2; exit 1; }
      done
      getcap /usr/bin/gamescope | grep -q "cap_sys_nice=eip"
      test -f /usr/lib/sysctl.d/70-gaming.conf
      test -f /etc/security/limits.d/99-gaming-nofile.conf
      grep -q "org.blender.Blender" /usr/share/forever-egg-soup/flatpaks/home.flatpaks
      egg-just --list | grep -q "onboard-home"
      egg-just verify-home >/dev/null
    fi
  '

# Distribution and Deployment

export-root variant="home":
  podman save "localhost/{{image_prefix}}-{{variant}}:{{tag}}" | sudo podman load

push variant="home":
  #!/usr/bin/env bash
  set -euo pipefail
  if [[ -z "{{registry}}" ]]; then
    echo "REGISTRY is unset. Run REGISTRY=ghcr.io/<user> just push {{variant}}" >&2
    exit 1
  fi
  podman push "localhost/{{image_prefix}}-{{variant}}:{{tag}}" "{{registry}}/{{image_prefix}}-{{variant}}:{{tag}}"

push-all:
  just --justfile "{{justfile()}}" registry="{{registry}}" image_prefix="{{image_prefix}}" tag="{{tag}}" push base
  just --justfile "{{justfile()}}" registry="{{registry}}" image_prefix="{{image_prefix}}" tag="{{tag}}" push home

build-iso variant="home":
  #!/usr/bin/env bash
  set -euo pipefail
  just --justfile "{{justfile()}}" image_prefix="{{image_prefix}}" tag="{{tag}}" export-root "{{variant}}"
  mkdir -p output
  sudo podman run --rm -it --privileged --pull=newer \
    --security-opt label=type:unconfined_t \
    -v "$PWD/output:/output" \
    -v /var/lib/containers/storage:/var/lib/containers/storage \
    -v "$PWD/config/bib-config.toml:/config.toml:ro" \
    "{{bib_image}}" \
    --type anaconda-iso \
    --local "localhost/{{image_prefix}}-{{variant}}:{{tag}}"

switch-local variant="home":
  #!/usr/bin/env bash
  set -euo pipefail
  read -r -p "Switch live OS to localhost/{{image_prefix}}-{{variant}}:{{tag}}? Type yes to continue: " reply
  if [[ "$reply" != "yes" ]]; then
    echo "Aborted."
    exit 1
  fi
  just --justfile "{{justfile()}}" image_prefix="{{image_prefix}}" tag="{{tag}}" export-root "{{variant}}"
  sudo bootc switch --transport containers-storage "localhost/{{image_prefix}}-{{variant}}:{{tag}}"

# Cleanup

clean:
  rm -rf output
