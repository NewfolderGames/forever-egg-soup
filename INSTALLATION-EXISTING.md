# Existing Machine Installation Guide

This guide explains how to replace an existing Bazzite 45 or Fedora Atomic installation with a `forever-egg-soup` Fedora 45 `bootc` image.

---

## Prerequisites and Safety Checks

Before switching away from Bazzite, record your current deployment and check your container signature policy.

1. Record the current deployment reference so you can identify Bazzite in GRUB if you roll back:
   ```bash
   rpm-ostree status
   ```
2. Back up critical files in `/var/home` and check any local overrides you made in `/etc`:
   ```bash
   ostree admin config-diff
   ```
3. Inspect `/etc/containers/policy.json` to confirm that `containers-storage` and your target registry allow deployment without `ublue-os` signatures.
   - Bazzite accepts `insecureAcceptAnything` for `containers-storage` and non-`ublue-os` registries by default, while enforcing sigstore signatures only under `ghcr.io/ublue-os`.
4. Confirm that `podman` and `just` are installed and that at least 40 GB of disk space is available on `/var`.

---

## Build and Verify the Target Image

These steps build and validate the `home` image locally before touching the booted OS deployment. Replace `home` with `base` if you want the `base` variant.

1. From the repository root, build the image:
   ```bash
   just build home
   ```
2. Run the `bootc` lint check:
   ```bash
   just lint home
   ```
3. Run the package verification check:
   ```bash
   just check-packages home
   ```

---

## Switch the Existing System

Choose **Option A** for direct local switching without a remote registry, or **Option B** when publishing to a personal OCI registry so `sudo bootc upgrade` works directly over the network.

### Option A: Switch from Local Container Storage

CAUTION: Switching images changes the booted OS root filesystem on the next reboot. Keep your previous Bazzite deployment as a GRUB rollback entry until verification completes.

1. Copy the rootless built image into root container storage:
   ```bash
   just export-root home
   ```
2. Stage the new `bootc` deployment without erasing the previous Bazzite entry:
   ```bash
   sudo bootc switch --transport containers-storage localhost/forever-egg-soup-home:45
   ```
3. Confirm with `sudo bootc status` that the staged deployment points to `localhost/forever-egg-soup-home:45`.
4. Reboot the machine to enter the new Fedora 45 `bootc` deployment.

When you rebuild the image later, run `just build home && just export-root home && sudo bootc upgrade` to apply updates.

### Option B: Switch from a Personal OCI Registry

1. Log in to your registry with `podman login`.
2. Push the built image to your registry namespace:
   ```bash
   REGISTRY=ghcr.io/<user> just push home
   ```
3. Switch the live OS to track your registry reference:
   ```bash
   sudo bootc switch ghcr.io/<user>/forever-egg-soup-home:45
   ```
4. Reboot the machine to enter the new Fedora 45 `bootc` deployment.

---

## Rollback to Bazzite

If the new deployment fails to boot or misses critical hardware behavior, return to your previous Bazzite deployment.

CAUTION: Do not run `bootc switch` again before rolling back or testing because keeping the previous deployment pinned in GRUB guarantees a fast recovery path.

1. Reboot the machine and select the previous Bazzite entry in the GRUB menu.
2. Once booted into Bazzite (or if booted into the new image and wanting to revert), run:
   ```bash
   sudo bootc rollback
   ```
3. Reboot again to make the restored deployment the default GRUB entry.

---

## Post-Switch Cleanup and First-Boot Onboarding

Because `bootc` preserves `/etc` and `/var/home` across an in-place switch, some Bazzite files remain until you review them.

### 1. Review Preserved `/etc` Overrides

1. List files in `/etc` that differ from the new `forever-egg-soup` image defaults:
   ```bash
   ostree admin config-diff
   ```
2. Remove stale Bazzite-specific repo files or obsolete overrides under `/etc/yum.repos.d/` only after confirming you no longer need them.

### 2. Verify `systemd-homed` Authentication

If Bazzite previously customized `/etc/authselect`, the preserved `/etc/authselect` configuration overrides the image default during the switch.

1. Check the active `authselect` profile:
   ```bash
   authselect current
   ```
2. If `with-systemd-homed` does not appear in the output, enable it manually:
   ```bash
   sudo authselect select local with-systemd-homed --force
   ```

Your existing `/etc/passwd` login continues to work normally after enabling `with-systemd-homed`.

### 3. Verify Preserved Homebrew and Flatpaks

Existing Homebrew packages under `/home/linuxbrew/.linuxbrew` and existing Flatpak applications under `/var/lib/flatpak` persist across the OS switch.

1. Run the onboarding recipe for your image to install Flatpaks, Homebrew tools, toolchains, and desktop settings:
   ```bash
   egg-just onboard-home
   ```
   - For the `base` image, run `egg-just onboard-base` instead.
2. Verify all installed components:
   ```bash
   egg-just verify-home
   ```
   - For the `base` image, run `egg-just verify-base` instead.

### 4. Finish Desktop and GPU Checks

1. Log out and back in so `render` and `video` group memberships, `environment.d` variables, and KDE Fcitx5 Wayland settings take effect.
2. Open **System Settings** -> **Keyboard** -> **Virtual Keyboard**, confirm **Fcitx 5** is active, and verify Hangul works in `fcitx5-configtool`.
3. Run `rocminfo` to verify AMDGPU compute access, then enable **HIP** inside Blender under **Edit** -> **Preferences** -> **System**.
4. Verify `/dev/ntsync` exists and test Steam, Gamescope, and Hyprland from SDDM.

### 5. Optional: Migrate an Existing User to `systemd-homed`

WARNING: Do not run `userdel` or overwrite `/var/home/<user>` before verifying a full external backup. Changing a user UID breaks rootless Podman subuid storage mappings and file ownership across `/var/home/<user>`.

If you prefer creating a separate `systemd-homed` account instead of converting your existing Bazzite user in place, run `egg-just create-homed-user <newuser> luks`.

If you want to convert your existing `/etc/passwd` account to `systemd-homed` manually:

1. Back up `/var/home/<user>` to external storage and record your numeric UID and GID with `id <user>`.
2. Log out of every graphical session for `<user>` and sign in as `root` or another `wheel` administrator on a TTY.
3. Move `/var/home/<user>` to `/var/home/<user>.bak` and remove the `/etc/passwd` entry with `sudo userdel <user>`.
4. Recreate the user with `systemd-homed` using the original UID:
   ```bash
   sudo homectl create <user> --uid=<uid> --storage=luks --shell=/usr/bin/bash -G wheel,render,video
   ```
5. Restore your files into `/home/<user>` once activated, verify ownership, and repair SELinux labels:
   ```bash
   sudo restorecon -vFR /var/home/<user>
   ```
