# Fresh Installation Guide

This guide explains how to build a Fedora 45 `bootc` installer ISO and install it on a clean `x86_64` machine.

---

## Prerequisites

The build workstation must have `podman`, `just`, `sudo` privileges, and at least 40 GB of free container storage. The target machine must boot via UEFI or BIOS GRUB and have a USB flash drive of at least 8 GB.

Two image variants exist:

- `base`: Fedora 45 KDE Plasma, development toolchains, container tools, Flatpak, Fcitx5 with Hangul, and Homebrew.
- `home`: Everything in `base`, plus Hyprland, AMDGPU ROCm compute libraries, creative tools, and gaming setups.

---

## Build the Image and Installer ISO

These commands build the `home` image by default. Replace `home` with `base` if you only want the `base` variant.

1. From the repository root, build the container image:
   ```bash
   just build home
   ```
2. Run the `bootc` lint check against the built image:
   ```bash
   just lint home
   ```
3. Run the package verification check inside the built container:
   ```bash
   just check-packages home
   ```
4. Generate the Anaconda installer ISO inside `./output`:
   ```bash
   just build-iso home
   ```
5. Confirm that the installer ISO exists at `./output/bootiso/install.iso`.

---

## Write the ISO to a USB Drive

CAUTION: Verify the target block device before running `dd` because `dd` overwrites every byte on that device.

1. Insert the USB drive and list block devices:
   ```bash
   lsblk -o NAME,SIZE,MODEL,TRAN
   ```
2. Replace `/dev/sdX` with the USB device path, unmount any mounted partitions, and write the ISO:
   ```bash
   sudo dd if=./output/bootiso/install.iso of=/dev/sdX bs=4M status=progress conv=fsync
   ```
3. Wait until `dd` finishes and run `sync` before removing the USB drive.

---

## Install with Anaconda

The configuration in [bib-config.toml](file:///var/home/newfolder/IdeaProjects/forever-egg-soup/config/bib-config.toml) enables the interactive Anaconda graphical installer. Anaconda handles disk partitioning, GRUB bootloader setup, locale selection, and initial account creation.

1. Boot the target machine from the USB drive.
2. In Anaconda, configure language, keyboard layout, timezone, and network access.
3. Select the installation destination disk and configure partitions or automatic partitioning with GRUB.
4. Create an administrative user account with `wheel` access.
   - If you plan to use `systemd-homed` for your primary account, name this installer account `installer`.
5. Complete the installation and reboot into the new system.

---

## Alternative: Direct Disk Provisioning with `bootc install`

Use `bootc install to-disk` when provisioning a secondary NVMe drive directly from an existing Linux environment without creating an ISO.

CAUTION: `bootc install to-disk` wipes the entire target disk and overwrites its partition table and bootloader.

1. Export the built image into root container storage:
   ```bash
   just export-root home
   ```
2. Verify the target disk path with `lsblk`, then replace `/dev/nvmeXn1` and run the installer:
   ```bash
   sudo podman run --rm --privileged --pid=host --security-opt label=type:unconfined_t -v /dev:/dev -v /var/lib/containers:/var/lib/containers \
     localhost/forever-egg-soup-home:45 \
     bootc install to-disk /dev/nvmeXn1
   ```
3. Reboot the machine and boot from `/dev/nvmeXn1`.

---

## First-Boot Onboarding

After the machine boots into the installed system, complete user setup, Flatpak installation, Homebrew tools, and toolchain configuration.

### 1. Optional: Create a `systemd-homed` User

`systemd-homed` stores portable LUKS-encrypted or directory-backed user records outside `/etc/passwd`. Because `authselect` enables `with-systemd-homed` in this image, SDDM and terminal logins recognize `systemd-homed` accounts automatically.

1. Log in as the temporary `installer` user.
2. Create your primary user with `luks` or `directory` storage:
   ```bash
   egg-just create-homed-user yourusername luks
   ```
3. Confirm that `homectl inspect yourusername` lists `wheel`, `render`, and `video` groups.
4. Log out of `installer` and log in as `yourusername` at SDDM.
5. After your new account works, lock or remove the temporary `installer` account if you no longer need it.

### 2. Run Base or Home Onboarding

Wait until `brew-setup.service` finishes unpacking `/home/linuxbrew/.linuxbrew` on first boot before running onboarding.

1. Check that `brew-setup.service` completed:
   ```bash
   systemctl status brew-setup.service
   ```
2. If `brew-setup.service` is still running, wait for it to finish before proceeding.
3. Run the onboarding recipe for your installed image:
   ```bash
   egg-just onboard-home
   ```
   - For the `base` image, run `egg-just onboard-base` instead.
4. Confirm that all system tools and drivers are active:
   ```bash
   egg-just verify-home
   ```
   - For the `base` image, run `egg-just verify-base` instead.

### 3. Configure Fcitx5 Hangul Input

`egg-just onboard-base` sets KDE Plasma Wayland to launch Fcitx5 as the virtual keyboard.

1. Log out of KDE Plasma and log back in.
2. Open **System Settings**, go to **Keyboard** -> **Virtual Keyboard**, and confirm that **Fcitx 5** is selected.
3. Open **Fcitx5 Configuration** (`fcitx5-configtool`), add **Hangul** to the current input method list, and bind your toggle key.

### 4. Verify Modern Linux Tools (`systemd-sysext`, `portablectl`, Quadlet)

- **System extensions (`systemd-sysext`)**: Place `.raw` images or directory trees under `/var/lib/extensions/` and run `sudo systemd-sysext refresh`.
- **Portable services (`portablectl`)**: Place portable service images under `/var/lib/portables/` and attach them with `sudo portablectl attach <image>`.
- **Rootless Podman Quadlet**: Place `.container`, `.network`, or `.volume` unit files under `~/.config/containers/systemd/` and run `systemctl --user daemon-reload`.

### 5. Verify `home` Image Features (Hyprland, ROCm, Gaming)

Skip this section if you installed the `base` image.

1. **Hyprland session**: Select **Hyprland** or **Hyprland (uwsm-managed)** on the SDDM login screen.
2. **AMDGPU and ROCm**: Log out and log back in after `egg-just setup-amdgpu` adds `render` and `video` groups, then run `rocminfo` to confirm your GPU agent appears.
3. **Blender HIP rendering**: Open Blender, open **Edit** -> **Preferences** -> **System**, select **HIP**, and enable your AMD GPU device.
4. **Steam, `ntsync`, and Gamescope**: Verify `/dev/ntsync` exists with `ls -l /dev/ntsync`, launch Steam, and use `gamescope` or **ProtonPlus** to manage Proton versions.
5. **Unity Hub**: Launch `unityhub` from the application menu or terminal to sign in and install your Unity Editor versions.

### 6. Optional: Point Future Updates to a Remote Registry

If you installed from a local ISO and later push images to a registry, switch the update source once.

1. Push the image from your build machine:
   ```bash
   REGISTRY=ghcr.io/<user> just push home
   ```
2. On the installed machine, switch tracking to that registry reference:
   ```bash
   sudo bootc switch ghcr.io/<user>/forever-egg-soup-home:45
   ```
3. Run `sudo bootc upgrade` whenever you want to pull newer image builds.
