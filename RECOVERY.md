# NixOS recovery

On the recovery USB and custom installer, `rescue` reopens this guide. The keyboard
layout is UK. In `less`, search with `/`, repeat with `n` and quit with `q`.
Use a second console with Alt+F2, Alt+F1 to return.

- Bad update? Try an older **NixOS generations** entry in Limine first.
  If it works, check `sudo nixos-rebuild list-generations` and select the
  previous generation with `sudo nixos-rebuild boot --rollback --no-reexec`
  if appropriate.
- Missing files? Start with **Copy files**. Failing disk? See **Disk errors**
  before mounting. Missing loader or no usable boot entry? See **Repair boot**.
- Never run Disko format, `mkfs`, `luksFormat` or `btrfs check --repair` here.

## Identify the disk

Verify the media against your saved checksum on a trusted machine. Use the
[signed recovery USB](INSTALL.md#signed-recovery-usb) from the firmware's
one-time boot menu. Secure Boot rejects the unsigned installer. If the USB
fails, stop and obtain trusted media accepted by the existing firmware keys.
Boot repair requires `nixos-enter`. Check that Secure Boot is enabled, the
keyboard layout is correct and no disk was automatically mounted or used for swap.

Use a trusted console. Run commands one at a time and stop on any error.

```sh
sudo -i
bootctl status --no-pager
lsblk -o NAME,MODEL,SERIAL,SIZE,RO,FSTYPE,FSVER,MOUNTPOINTS
ls -l /dev/disk/by-id/
swapon --show
```

Use the whole **installed** disk ID below, without `-partN`. Match the
serial, FAT ESP on partition 1 and LUKS2 on partition 2. Check that neither
is mounted, no disk swap is active, `/mnt` is empty and `cryptroot` is free.
For a different layout check the machine's own records first.

```sh
disk=/dev/disk/by-id/REPLACE-ME
lsblk -f "$disk"
mkdir -p /mnt
ls -la /mnt /dev/mapper
```

## Disk errors

Check `dmesg -T`, `smartctl -x "$disk"` and, for NVMe, `nvme smart-log "$disk"`.
Some USB bridges hide this information. For I/O errors, minimise reads.
For irreplaceable data, power off and seek specialist help. Otherwise use
`ddrescue -n "$disk" /safe/disk.img /safe/disk.map` to image the unopened
disk to a **different**, healthy mounted volume with space for the entire
drive. Check `findmnt -M /safe`, `df -h /safe` and use fresh filenames.
Keep the map for resuming. Use TestDisk or PhotoRec only on a working copy;
encrypted data needs the original header and a valid passphrase.

## Copy files

Use either passphrase. Open LUKS read-only and disable Btrfs log replay.
Mount `@home` for user files, or `@` for `/etc/nixos`.

```sh
cryptsetup open --readonly "${disk}-part2" cryptroot
mount -o ro,rescue=nologreplay,subvol=@home /dev/mapper/cryptroot /mnt
findmnt -M /mnt
ls -la /mnt
```

Use a separate, healthy encrypted Linux filesystem for the copy. Example
for an existing LUKS volume: replace the destination UUID from `lsblk -f`.
Confirm the device and free space. Copy into a new directory and compare;
the second `rsync` should list no changes. Check important files before repair.

```sh
cryptsetup open /dev/disk/by-uuid/DESTINATION-UUID safe
mkdir -p /safe
mount /dev/mapper/safe /safe
findmnt -M /safe
df -h /safe
copy=$(mktemp -d /safe/rescue.XXXXXXXX)
rsync -aHAX --numeric-ids /mnt/ "${copy:?}/"
rsync -aHAXnci --numeric-ids /mnt/ "${copy:?}/"
umount /mnt
cryptsetup close cryptroot
umount /safe
cryptsetup close safe
```

## Repair boot

Only on a trusted, healthy disk with the standard layout. This mounts it
read-write and `nixos-enter` runs the installed system's activation code.
Keep the original `/var/lib/sbctl` keys. If missing, stop. Do not generate
new keys, re-enrol firmware or reformat the ESP.

```sh
cryptsetup open "${disk}-part2" cryptroot
mount -o subvol=@,compress=zstd:3,noatime /dev/mapper/cryptroot /mnt
mount -o subvol=@home,noatime /dev/mapper/cryptroot /mnt/home
mount -o subvol=@nix,noatime /dev/mapper/cryptroot /mnt/nix
mount -o umask=0077 "${disk}-part1" /mnt/boot
findmnt -R /mnt
ls -ld /mnt/var/lib/sbctl/keys
nixos-enter --root /mnt
nixos-rebuild list-generations
```

Inside the installed system, choose **one** command. Both use retained
generations and work even when the channels or configuration are broken.

- Bad current generation, previous one known good:
  `nixos-rebuild boot --rollback --no-reexec --offline`
- Missing or damaged Limine, current generation known good:
  `nixos-rebuild boot --install-bootloader --store-path "$(readlink -e /nix/var/nix/profiles/system)"`

Check that Limine is signed and has a firmware entry. `exit` returns to
the live system. Close the disk, unmount any other volumes and power off
before removing the USB.

```sh
exit
sbverify --cert /mnt/var/lib/sbctl/keys/db/db.pem /mnt/boot/efi/limine/BOOTX64.EFI
efibootmgr
umount -R /mnt
cryptsetup close cryptroot
```

After boot, check `sudo sbctl status` and `systemctl --failed`. Correct
the broken configuration before the next update. Rolling back a generation
leaves `/etc/nixos`, channels and user data in place.

An older generation can restore former `wheel` memberships or remove a
newer login while leaving its home intact. Check `getent group wheel`.
After restoring an account, compare `id -u alex` with `stat -c %u /home/alex`
and check `sudo passwd -S alex`, substituting the actual login. If ownership
matches and the password is unexpectedly locked (`L`), set a new one with
`sudo passwd alex`.

## Restore a Restic snapshot

Use the separate recovery details. For a remote repository, connect with
`nmtui` only when needed. Keep credentials out of shell history. Example
with a local repository at `/backup` and a separate encrypted destination
mounted at `/safe`. Check both mounts and free space. Enter the password
at the prompt and choose a snapshot ID from the list.

```sh
findmnt -M /backup
findmnt -M /safe
df -h /safe
restic -r /backup snapshots
restore=$(mktemp -d /safe/restore.XXXXXXXX)
restic -r /backup restore SNAPSHOT_ID --include /etc/nixos --target "${restore:?}" --verify
ls -la "$restore/etc/nixos"
```

Inspect the restored files before copying any back. Unmount external
filesystems, close their encrypted mappings and run `systemctl poweroff`.
