# Install NixOS 26.11

Use a **blank disk** on an x86-64 UEFI machine dedicated to NixOS. For an installed system
see [existing machines](#existing-machines) or [recovery](RECOVERY.md).
Read the [security boundaries](SECURITY.md) first. Run one block at a
time and stop on any error.

## Installation media

Use the standard NixOS 26.11 installer, or build the optional [custom
image](installer.nix) on NixOS from a fresh, reviewed public checkout:

```sh
git clone --depth 1 https://github.com/yozies/yznixosconfig.git
cd yznixosconfig
NIXOS_CONFIG="$PWD/installer.nix" nixos-rebuild build-image --image-variant iso-installer
```

The custom image includes the starter files, guides and **everything in
`modules/`**. Keep machine files, credentials and personal settings outside
that directory. It has a UK keymap, SSH disabled and an offline guide (`rescue`).
Check the model, size and serial of a spare USB stick before writing
`result/iso/nixos-yz-*.iso` as a disk image. This overwrites the stick.
Verify the written bytes. The installer is unsigned.

Boot in UEFI mode. Use `nmtui` for Wi-Fi. Start `sudo -i` and stay in
that root shell. **On standard media**, get the public configuration:

```sh
git clone --depth 1 https://github.com/yozies/yznixosconfig.git
```

**On custom media**, use the bundled copy instead:

```sh
cp -R --no-preserve=mode /iso/yznixosconfig .
```

On either installer, review the configuration before running it as root:

```sh
cd yznixosconfig
bootctl status --no-pager
efibootmgr -v
lsblk -o NAME,MODEL,SERIAL,SIZE,FSTYPE,MOUNTPOINTS
swapon --show
ls -l /dev/disk/by-id/
```

The starters let Limine update the firmware boot order. Stop if another
installation still needs a boot entry named `Limine`: the NixOS 26.11
installer can replace that entry even if it points at a different disk.

All profiles use one stable channel. The first build also needs network
access for [Disko](modules/disk.nix) and, on workstations, [Home Manager](modules/workstation.nix).

```sh
nix-channel --add https://channels.nixos.org/nixos-26.11 nixos
nix-channel --update nixos
nix-channel --list
```

## Prepare the disk

Leave disk swap off. Verify the keyboard layout before entering passphrases
(`loadkeys uk` at a text console). In [disk-config.nix](disk-config.nix)
replace `<disk-id>` with the **whole disk** name from `/dev/disk/by-id/`,
without a `-partN` suffix. Build the partitioning tool:

```sh
nano disk-config.nix
disk=$(nix-instantiate --eval --raw disk-config.nix -A disko.devices.disk.system.device) || exit 1
nix-build '<nixpkgs/nixos>' -I "nixos-config=$PWD/disk-config.nix" -A config.system.build.formatMount -o prepare || exit 1
lsblk -o NAME,TYPE,MODEL,SERIAL,SIZE,RO,FSTYPE,MOUNTPOINTS "$disk"
wipefs -n "$disk"
mkdir -p /mnt
findmnt -R /mnt || true
ls -la /mnt /dev/mapper
```

**The next command partitions and formats the disk.** Match its model,
size and serial. Require a blank writable disk with no partitions,
signatures, mounts or dependants, `/mnt` empty and unmounted, and
`cryptroot` unused. Enter the daily passphrase twice.

```sh
./prepare/bin/disko-format-mount || exit 1
lsblk -o NAME,SIZE,FSTYPE,FSVER,MOUNTPOINTS "$disk"
findmnt -R /mnt
```

Confirm a 1 GiB FAT32 ESP at `/mnt/boot` and LUKS2 on partition 2 with
`cryptroot` backing `/mnt`, `/mnt/home` and `/mnt/nix`. Add an independent
recovery passphrase. Verify LUKS2, two slots and no automatic unlock tokens.
Test both passphrases separately and keep recovery material offline.

```sh
luks=${disk}-part2
cryptsetup luksAddKey "$luks"
cryptsetup luksDump "$luks"
cryptsetup open --test-passphrase --key-slot 0 "$luks"
cryptsetup open --test-passphrase --key-slot 1 "$luks"
```

## Configure the machine

For Server set `starter=server-configuration.nix` in the first line.
Disko supplies the filesystems; the generator keeps the starter and
adds the hardware scan.

```sh
starter=configuration.nix
target=/mnt/etc/nixos
install -d -m 755 "$target"
cp -R modules "$target/"
install -m 644 disk-config.nix LICENSE NOTICE.md "$target/"
install -m 644 "$starter" "$target/configuration.nix"
nixos-generate-config --no-filesystems --root /mnt
nano "$target/configuration.nix"
```

Set `user` and `networking.hostName`. Choose **one** [profile](SECURITY.md#policies).
On workstations replace `enterprise.nix` with `specialized.nix` or
`privileged.nix` if needed. Both starters leave SSH off. You can configure
[separate workstation logins](modules/recipes.md#separate-workstation-logins)
now or add them later. Defaults are London, British English and UK keyboards.

The Server starter includes [OpenCode](SECURITY.md#opencode) for troubleshooting.
Remove the `server-opencode.nix` import to omit it.

## Install NixOS and sign Limine

The first pass installs the tools on encrypted storage. Create signing
keys once on a **fresh installation**. Keep existing keys for recovery.

```sh
cd /
profile=$(readlink -e /nix/var/nix/profiles/per-user/root/channels)
nixos-install --root /mnt --channel "$profile" --no-bootloader --no-root-passwd
nixos-enter --root /mnt -c 'sbctl create-keys'
```

Install the signed loader. Replace `operator` with your login. Repeat the
`passwd` command for each additional login, using distinct passwords.

```sh
nixos-install --root /mnt --channel "$profile" --no-root-passwd
nixos-enter --root /mnt -c 'passwd operator'
nixos-enter --root /mnt -c 'nix-channel --add https://channels.nixos.org/nixos-26.11 nixos'
nixos-enter --root /mnt -c 'sbverify --cert /var/lib/sbctl/keys/db/db.pem /boot/efi/limine/BOOTX64.EFI'
nixos-enter --root /mnt -c 'sbctl status'
efibootmgr
```

Require `Signature verification OK`. If installation stops, check the
mounts and resume at the failed step.
Never repeat formatting. Preserve `/mnt/var/lib/sbctl` and the machine files.

## Enrol and boot

Confirm the Limine boot entry. Follow the [sbctl enrolment instructions](https://github.com/Foxboron/sbctl#key-creation-and-enrollment)
and the machine's firmware requirements using the **target's** keys
via `nixos-enter --root /mnt`. Preserve trust for other operating systems
and hardware. Stop if you cannot restore the prior firmware keys.
Enable Secure Boot, reboot, unlock and log in as the administrator.
Confirm Secure Boot is enabled, Setup Mode is disabled and persistent
mounts are encrypted:

```sh
sudo sbctl status
sudo sbverify --cert /var/lib/sbctl/keys/db/db.pem /boot/efi/limine/BOOTX64.EFI
lsblk -f
swapon --show
sudo nix-channel --list
sudo systemctl start nixos-upgrade.service
systemctl list-timers nixos-upgrade.timer
```

### Signed recovery USB

Prepare this **on each installed machine**, while it works. The installer
ISO is unsigned. The recovery image bundles a live NixOS system, kernel and
boot arguments in one EFI file. It runs in RAM, without a channel or the
installer's full firmware collection. Firmware must be able to load the
whole file (about 540 MiB in the tested build). Test boot, keyboard,
storage and any required network adapter on the actual machine.

In a root shell (`sudo -i`), use a clean, root-owned checkout. Review
`installer.nix` and its inputs before building and signing. Keep the signing
keys on the encrypted machine.

```sh
work=$(mktemp -d /root/recovery.XXXXXXXX)
git clone --depth 1 https://github.com/yozies/yznixosconfig.git "$work"
cd "$work"
less installer.nix
NIXOS_CONFIG="$PWD/installer.nix" nixos-rebuild build-image --image-variant recovery
db=/var/lib/sbctl/keys/db
sbsign --key "$db/db.key" --cert "$db/db.pem" --output BOOTX64.EFI result/nixos-recovery.efi
sbverify --cert "$db/db.pem" BOOTX64.EFI
lsblk -o NAME,MODEL,SERIAL,SIZE,FSTYPE,PARTTYPE,MOUNTPOINTS
```

Use a separate USB stick with an **empty FAT32 EFI system partition** and
at least 1 GiB free. Check its model and serial. Use its **partition** ID
below. Never use the installed ESP. Confirm the mount and free space:

```sh
usb=/dev/disk/by-id/REPLACE-ME-part1
mount --mkdir -o umask=0077 "$usb" /mnt/recovery
findmnt -M /mnt/recovery
ls -la /mnt/recovery
df -h /mnt/recovery
```

Copy only the signed file. Remount read-only and compare the copy:

```sh
mkdir -p /mnt/recovery/EFI/BOOT
cp BOOTX64.EFI /mnt/recovery/EFI/BOOT/
umount /mnt/recovery
mount -o ro "$usb" /mnt/recovery
cmp BOOTX64.EFI /mnt/recovery/EFI/BOOT/BOOTX64.EFI
sbverify --cert "$db/db.pem" /mnt/recovery/EFI/BOOT/BOOTX64.EFI
sha256sum BOOTX64.EFI
umount /mnt/recovery
exit
```

Save the checksum separately. Use the one-time UEFI boot menu with Secure
Boot enabled. Check `bootctl status`, `rescue` and [read-only access](RECOVERY.md#copy-files)
using the recovery passphrase. Unmount, close the mapping and power off.
Store the USB securely: it allows passwordless administration of the live
system. Remove the temporary checkout and signed copy after testing.

## Existing machines

Keep the machine's hardware scan, disk configuration, accounts, keys and
personal files. Never format an installed system. If the existing hardware
scan owns the filesystems, keep it. Check [SSH access](SECURITY.md#ssh-access)
from a second login with a console open.

To update the shared modules, [pause upgrades](README.md#test-a-change),
back up `/etc/nixos` and compare the installed files with GitHub:

```sh
stage=$(sudo mktemp -d /etc/nixos-update.XXXXXXXX)
echo "$stage"
sudo git clone --depth 1 https://github.com/yozies/yznixosconfig.git "$stage"
sudo diff -ru --no-dereference /etc/nixos/modules "$stage/modules"
```

Review the diff. Exit 1 means differences; stop on errors. To apply it,
swap just the modules and refresh the notices:

```sh
sudo mv -T --exchange "$stage/modules" /etc/nixos/modules
sudo install -m 644 "$stage/LICENSE" "$stage/NOTICE.md" /etc/nixos/
```

Existing servers get OpenCode only if you add
`(import ./modules/server-opencode.nix "operator")` to `imports`, substituting
your login. After switching, sign in again and type `c` in Bash.

Check the [migration notes](#first-upgrade-to-profiles), then [test and
switch](README.md#test-a-change). The old modules are in `$stage/modules`.
To undo, repeat the `mv` command and restore any edited host files before
rebooting. Resume the timer once the saved configuration is correct.

### First upgrade to profiles

Replace `modules/workstation.nix` and any `modules/security/{specialized,privileged}.nix`
import with **one** [workstation profile](README.md). On servers replace
`modules/common.nix` with `modules/profiles/server.nix`. Edit the actual host
file if `configuration.nix` imports it. Keep the existing state versions.
If the machine disables NetworkManager, remove `networkmanager` from its
account groups. The new workstation starter does this automatically.

Move `stylix.image` to the [wallpaper preference](modules/recipes.md#wallpaper)
and system tmux settings into Home Manager. Remove other Stylix settings
and separate Home Manager imports. After switching, check `sudo nix-channel --list`.
Keep `nixos`. Remove obsolete subscriptions with `sudo nix-channel --remove home-manager`
and `sudo nix-channel --remove stylix` once no local imports use them.

For personal shortcuts, replace `desktop-menu` with `walker` and
`desktop-terminal foot` with `foot`. For `desktop-terminal files`, use
[Foot's folder shortcut](README.md#desktop) or `open .` in the shell.

The signed-tag updater (`nixos-update-config`) is retired. Keep local
personal imports in `/etc/nixos` and review their updates separately.
After a successful switch and reboot:

- If used only for the updater, revoke the `personal-github` deploy key in
  the private repository. Remove its `Host` block from `/root/.ssh/config`
  and the matching `/root/.ssh/personal-github` key pair.
- Check `/var/lib/nixos-config` for private history, accepted tags and
  signers. Retain any audit or rollback material securely before removing
  the old bare repository. Review `/root/platform.pub`, `/root/personal.pub`
  and old `/etc/nixos-update.*` copies for the same reason.
- Verify `nixos-upgrade.timer` is active and `nixos-upgrade-check.timer` is
  gone. Retire the old watchdog and lock files in `/var/lib/nixos-upgrade`
  once you no longer need to roll back to the previous updater.

## Upstream templates

Compare the [NixOS generator](https://github.com/NixOS/nixpkgs/tree/nixos-26.11/nixos/modules/installer/tools),
[Disko quickstart](https://github.com/nix-community/disko/blob/v1.13.0/docs/quickstart.md)
and [Home Manager](https://github.com/nix-community/home-manager/tree/release-26.11).
Run `nixos-generate-config --no-filesystems --dir DIR` as root or
`home-manager init --no-flake DIR` as the user in separate empty directories.
