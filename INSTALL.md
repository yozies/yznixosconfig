# Install a workstation or server

These steps are for a **fresh NixOS 26.11 UEFI installation**. For an existing
system, see [recovery](RECOVERY.md) or [changing an installed system](#changing-an-installed-system).
The [test guide](tests/README.md) covers disposable virtual machines.

## Prepare the machine

On a trusted source machine, clone the repository:

```sh
git clone --no-checkout https://github.com/yozies/yznixosconfig.git
cd yznixosconfig
```

For a [signed release](SECURITY.md#signed-configuration-releases), obtain the
version, full tag object ID and SSH public key fingerprint through an
independent trusted channel. Save the single public key as `platform.pub`
outside the checkout. Substitute the confirmed values and compare the
fingerprint before continuing:

```sh
version=v0.1.0
tag=REPLACE_WITH_FULL_TAG_OBJECT_ID
pub=../platform.pub
ssh-keygen -lf "$pub"
```

Verify the tag and check out the exact signed commit. Stop on any failure:

```sh
(
  set -eu
  [[ $tag =~ ^[0-9a-f]{40}$ ]]
  test "$(git rev-parse --verify "refs/tags/$version")" = "$tag"
  signers=$(mktemp)
  trap 'rm -f "$signers"' EXIT
  read -r type key _ <<< "$(cat "$pub")"
  printf 'platform namespaces="git" %s %s\n' "$type" "$key" > "$signers"
  target=$(git -c gpg.openpgp.program=false -c gpg.x509.program=false \
    -c gpg.ssh.program=ssh-keygen -c gpg.ssh.allowedSignersFile="$signers" \
    -c gpg.minTrustLevel=fully verify-tag --format='%(tag) %(type) %(object)' "$tag")
  read -r name type commit <<< "$target"
  [[ $name == "$version" && $type == commit ]]
  git switch --detach "$commit"
)
```

For a **manual installation** from a development snapshot, explicitly
select a separately reviewed commit with `git switch --detach COMMIT_ID`
instead. This path requires your own source review and works before the
first release. Never use it to bypass failed release verification.

Review `git log -1`, the disk layout and modules before using them as root.
Export the reviewed commit, including both starters and the shared modules.
Keep machine files, credentials and personal profiles out of the archive.
The target needs no Git credentials.

```sh
git archive -o platform.tar HEAD modules disk-config.nix configuration.nix server-configuration.nix home.nix INSTALL.md RECOVERY.md SECURITY.md LICENSE NOTICE.md
sha256sum platform.tar
```

Use the standard NixOS 26.11 minimal or graphical installer and bring
`platform.tar` separately, or [build a single USB image](#single-usb-image).
Check the firmware's existing keys and recovery procedure before changing
Secure Boot enrolment. Boot in **UEFI** mode and get online.

### Single USB image

On NixOS 26.11, build from the checkout with the archive above beside
[installer.nix](installer.nix). Run as an ordinary user:

```sh
NIXOS_CONFIG="$PWD/installer.nix" nixos-rebuild build-image --image-variant iso-installer
```

Write `result/iso/nixos-yz-*.iso` as a disk image to a spare USB stick.
Confirm the target by model, serial and size first. This overwrites the
stick. Verify the written bytes against the ISO and eject it safely.
The live system uses a UK keyboard, has SSH off and carries the archive
at `/iso/platform.tar`. Anyone with the stick can read it. Installation
still needs a network connection for downloads. Like the standard installer
it is unsigned; signing the installed system is a [separate step](#install-and-sign).
Use trusted media and verify the archive against the original digest before
extracting it. Type `rescue` on the installer for the [offline repair guide](RECOVERY.md).

### Open the archive

Use `nmtui` for Wi-Fi. In an installer terminal, run `sudo -i`. Use that
root shell for the rest of the installation. Run one block at a time and
stop on any error. Adjust the archive path on standard media. Compare this
digest with the one recorded on the source machine:

```sh
sha256sum /iso/platform.tar
```

Only extract the archive if the digests match:

```sh
tar --no-same-owner --one-top-level=platform -xf /iso/platform.tar
cd platform
```

### Inspect the machine

```sh
bootctl status --no-pager
lsblk -o NAME,MODEL,SERIAL,SIZE,FSTYPE,MOUNTPOINTS
swapon --show
ls -l /dev/disk/by-id/
```

Leave disk swap off. Check the live keyboard layout before entering
passphrases. On a text console, `loadkeys uk` selects the UK layout.

## Channel setup

Subscribe as root on the installer. Both roles need NixOS:

```sh
nix-channel --add https://channels.nixos.org/nixos-26.11 nixos
```

**Workstations only:** add the matching Home Manager and Stylix releases.
The first build needs GitHub access for the desktop modules and their
locked dependencies.

```sh
nix-channel --add https://github.com/nix-community/home-manager/archive/release-26.11.tar.gz home-manager
nix-channel --add https://github.com/nix-community/stylix/archive/release-26.11.tar.gz stylix
```

**Both roles:** refresh all selected channels together before partitioning.

```sh
nix-channel --update
nix-channel --list
```

Daily updates stay on the selected release. For a release upgrade, review
the release notes and change all subscriptions together. Keep `system.stateVersion`
and `home.stateVersion` at their original values unless a migration requires it.

## Prepare the disk

For a **new, blank disk**, replace `<disk-id>` in [disk-config.nix](disk-config.nix)
with the whole disk's name from `/dev/disk/by-id/` (no `-partN` suffix).
The installer and installed system use this same file. For an existing
installation, [mount it for recovery](#mount-for-recovery) instead.

```sh
layout=disk-config.nix
nano "$layout"
```

### Check the selected disk

Build the format and mount command from the [pinned Disko module](modules/disk.nix).
This step downloads the tools without writing to the target.

```sh
disk=$(nix-instantiate --eval --raw "$layout" -A disko.devices.disk.system.device) || exit 1
nix-build '<nixpkgs/nixos>' -I "nixos-config=$PWD/$layout" -A config.system.build.formatMount -o prepare || exit 1
lsblk -o NAME,TYPE,MODEL,SERIAL,SIZE,RO,FSTYPE,MOUNTPOINTS "$disk"
wipefs -n "$disk"
mkdir -p /mnt
findmnt -R /mnt || true
ls -la /mnt /dev/mapper
```

**The next command partitions and formats the disk.** Match the model,
size and serial to the intended drive. Require one writable, blank disk
without partitions, signatures, dependent devices or mounts. `/mnt` must
be empty and unmounted, and `cryptroot` unused. Enter the daily passphrase
twice when Disko prompts.

```sh
./prepare/bin/disko-format-mount || exit 1
lsblk -o NAME,SIZE,FSTYPE,FSVER,MOUNTPOINTS "$disk"
findmnt -R /mnt
```

Confirm the 1 GiB FAT32 ESP at `/mnt/boot` and LUKS2 on partition 2 with
`cryptroot` backing `/mnt`, `/mnt/home` and `/mnt/nix`. For `luksAddKey`,
enter the daily passphrase, then a **different recovery passphrase**.

```sh
luks=${disk}-part2
cryptsetup luksAddKey "$luks"
```

### Verify the target

Check LUKS version **2**, both passphrase slots and no automatic unlock
tokens. Test each passphrase in its own slot and store recovery separately.

```sh
cryptsetup luksDump "$luks"
cryptsetup open --test-passphrase --key-slot 0 "$luks"
cryptsetup open --test-passphrase --key-slot 1 "$luks"
```

## Configure the machine

From the extracted archive, select **one** starter for a fresh installation.
For a **workstation**:

```sh
starter=configuration.nix
```

For a **server** instead:

```sh
starter=server-configuration.nix
```

Install the starter and the selected disk configuration. Disko supplies
the mounts and LUKS device, so exclude them from the hardware scan:

```sh
target=/mnt/etc/nixos
install -d -m 755 "$target"
cp -R modules "$target/"
install -m 644 disk-config.nix LICENSE NOTICE.md "$target/"
install -m 644 "$starter" "$target/configuration.nix"
nixos-generate-config --no-filesystems --root /mnt
nano "$target/configuration.nix"
```

The generator keeps the starter and writes `hardware-configuration.nix`.
Keep machine-specific adjustments in `configuration.nix` so you can repeat the scan.

- Set `user` and `networking.hostName`. The example `operator` account is a
  local administrator. Set its password during installation, outside Nix.
- Keep `boot.loader.efi.canTouchEfiVariables = true` on machines that support
  writing EFI boot entries. Both roles inherit signed Limine from the baseline.
- The workstation starts with the Enterprise policy. For a dedicated workstation
  add `./modules/security/specialized.nix` to `imports`. For an administration
  workstation add `./modules/security/privileged.nix` instead. Review the
  [policy limits](SECURITY.md) and keep everyday users out of `wheel`.
  All three include [OpenCode](SECURITY.md#opencode). To omit it for the
  starter account, set `home-manager.users.${user}.programs.opencode.enable = false;`.

The defaults are London, British English and UK keyboards. To override
them, add settings inside the outer braces in `configuration.nix`. For example:

```nix
time.timeZone = "Europe/Berlin";
i18n.defaultLocale = "de_DE.UTF-8";
console.keyMap = "de-latin1";
services.xserver.xkb.layout = "de"; # Workstation only
```

## Install and sign

The first pass installs the tools to create signing keys on the encrypted
target. Copy the complete channel profile so the first rebuild has the
same modules.

```sh
cd /
profile=$(readlink -f /nix/var/nix/profiles/per-user/root/channels)
nixos-install --root /mnt --channel "$profile" --no-bootloader --no-root-passwd
```

Create keys **once, on a fresh installation**. If recovering an existing
machine, use its original `/var/lib/sbctl` keys. New ones will not match
the firmware.

```sh
nixos-enter --root /mnt -c 'sbctl create-keys'
```

The second pass installs the signed loader. Replace `operator` with the
login chosen above.

```sh
nixos-install --root /mnt --channel "$profile" --no-root-passwd
nixos-enter --root /mnt -c 'passwd operator'
nixos-enter --root /mnt -c 'sbctl verify /boot/efi/limine/BOOTX64.EFI'
efibootmgr
```

The profile contains the downloaded modules. To register the update URLs,
run `nixos-enter --root /mnt` and repeat just the `nix-channel --add` lines
for this role from [channel setup](#channel-setup). Check `nix-channel --list`
inside the target, then `exit` back to the installer.

### If installation stops

Inspect `lsblk -f`, `findmnt -R /mnt` and `cryptsetup luksDump "$luks"`.
Resume at the first incomplete step. Do **not** repeat partitioning or
formatting. Preserve the machine's `configuration.nix` and any keys in
`/mnt/var/lib/sbctl`. You can repeat `nixos-install` after fixing the cause.
If only the password step failed, repeat just `passwd` inside the target.

## Enrol and boot

Check for a signed loader and a Limine boot entry. From the installer, inspect
the target's keys and firmware state:

```sh
nixos-enter --root /mnt -c 'sbctl status'
```

Enrol the target's keys according to the [sbctl instructions](https://github.com/Foxboron/sbctl#key-creation-and-enrollment)
and the machine's firmware requirements. Run `sbctl` for the installed system
via `nixos-enter --root /mnt`. Preserve existing trust requirements for
other operating systems and hardware. If you cannot restore the prior keys,
stop before changing firmware. Enable Secure Boot, reboot, unlock the disk
and log in.

Check `sudo nix-channel --list` as the new administrator. If any subscriptions
are missing, repeat [channel setup](#channel-setup) as root on the installed
machine. Verify that Secure Boot is enabled, Setup Mode is disabled, the
mounts are encrypted and the first daily rebuild succeeds:

```sh
sudo sbctl status
sudo sbctl verify /boot/efi/limine/BOOTX64.EFI
lsblk -f
swapon --show
zramctl
sudo systemctl start nixos-upgrade.service
systemctl list-timers 'nixos-upgrade*.timer'
```

On a workstation, open **Super+U** to check the last update and next run.
The server is ready for local console use. See [updates and recovery](README.md#updates-and-recovery)
for logs and rollback.

## Mount for recovery

If no generation boots, use [trusted live media](SECURITY.md#recovery-media)
that the firmware accepts. Secure Boot will reject the unsigned installer.
On the custom installer, `rescue` opens `/etc/RECOVERY.md`. Start with
[read-only file recovery](RECOVERY.md#copy-files) if data is at risk.
[Repair boot](RECOVERY.md#repair-boot) covers mounting the standard layout,
rolling back a generation and reinstalling signed Limine without downloads.

On the **installation ISO** you can also use Disko for the read-write
mount step. Check the disk ID and serial. Start with `/mnt` empty and
unmounted and `cryptroot` closed. With the extracted archive and
[configured layout](#prepare-the-disk), build **only** the mount command:

```sh
nix-build '<nixpkgs/nixos>' -I "nixos-config=$PWD/$layout" -A config.system.build.mount -o recover || exit 1
./recover/bin/disko-mount
```

Resume at `findmnt -R /mnt` in **Repair boot**.

## Desktop module maintenance

Use **Super+U → Update everything** or `nixos-update-config --all` for a
complete update. The daily service first updates NixOS and applications
using the active generation's Home Manager and Stylix sources.

On a workstation, the command then refreshes Home Manager and Stylix in
a temporary channel profile. It tests both alongside any [Git changes](#optional-configuration-updates-from-git)
in one build. Only accepting the trial installs the new desktop channels
for future rebuilds. Private repository access is optional.

To update **only** the desktop modules manually, note the current channel
generation number first. Use the matching branches from
[channel setup](#channel-setup) and avoid overlapping the daily update.

```sh
sudo nix-channel --list-generations
sudo nix-channel --update home-manager stylix --option tarball-ttl 0
sudo nixos-rebuild build
system=$(readlink -f result)
sudo nixos-rebuild dry-activate --store-path "$system"
```

Test the result with `sudo nixos-rebuild test --store-path "$system"`.
If satisfied, run `sudo nixos-rebuild switch --store-path "$system"` to
adopt the pair for future automatic updates. Log out and back in to check
the desktop. If you reject the candidate, restore the previous channel profile
with `sudo nix-channel --rollback NUMBER` before another manual rebuild.
This restores all channels, including NixOS. If you already switched,
also switch back to the previous system generation.

## Optional disk swap

Both roles enable `zramSwap` with the NixOS defaults. On 26.11 this means
Zstd compression and a logical capacity of half the installed RAM, allocated
on demand. There is no disk reservation or hibernation setup.

If a machine needs more room for occasional memory spikes, add a lower
priority swap file. On the installed system, check that `/` is Btrfs on
the unlocked LUKS device and `/swap` doesn't already exist. Create a
dedicated subvolume so the active swap file stays out of root snapshots:

```sh
findmnt -T / -o TARGET,SOURCE,FSTYPE
sudo btrfs subvolume create /swap
sudo chmod 700 /swap
findmnt -T /swap -o TARGET,SOURCE,FSTYPE
```

Confirm `/swap` is on the same encrypted filesystem. In that machine's
`configuration.nix`, add:

```nix
swapDevices = [
  { device = "/swap/swapfile"; size = 4096; priority = 1; }
];
```

NixOS creates the Btrfs swap file. This example reserves 4 GiB (4096 MiB)
and prefers ZRAM, whose default priority is 5. Run `sudo nixos-rebuild switch`
and check `swapon --show` for both devices. No additional unlock is needed.

## Optional backups

Leave [the backup module](modules/backups.nix) out of `imports` until the
destination is ready. It uses the NixOS Restic client on either role. For a
NAS, prefer an authenticated Restic endpoint over HTTPS so the client can
connect directly without mounting a network share.

1. Provision a separate encrypted Restic repository for this machine. Set up
   [recovery access and retention](SECURITY.md#backup-access) on the destination.
2. Create `/var/lib/restic-client` as root with mode `0700`. Put the Restic
   repository location (including any required connection credentials) in
   `repository` and its encryption password in `password`. Both are root-owned
   files with mode `0600`, read at runtime.
3. Add `./modules/backups.nix` to the machine's `imports` in `configuration.nix`.
   Rebuild with `sudo nixos-rebuild switch` when ready to start backing up.

The backup includes `/etc/nixos` and `/home`, excluding `/home/*/.cache`.
Restic does not cross into other filesystems or nested Btrfs subvolumes.
Add each additional source explicitly in the machine's configuration. For
example, to include a data disk, add `services.restic.backups.machine.paths = [ "/srv/data" ];`.
Use consistent database exports for live databases.

The timer runs daily at 02:00 local time with up to 15 minutes of jitter and
catches up after missed runs. Failures retry after 30 minutes, limited to
three starts in two hours. The job never initialises a repository or prunes
snapshots. Each successful backup is followed by a repository structure check.

After enabling, check the first run and practise restoring to a fresh directory:

```sh
sudo systemctl start restic-backups-machine.service
sudo journalctl -u restic-backups-machine.service -n 30
sudo restic-machine snapshots
restore=$(sudo mktemp -d /var/tmp/restic-restore.XXXXXXXX)
sudo restic-machine restore latest --include /etc/nixos --target "$restore" --verify
sudo ls -la "$restore/etc/nixos"
```

Periodically run `sudo restic-machine check --read-data` to verify all stored
data and test a restore using the separate recovery credentials.

## Personal settings

The workstation starter enrols the local account in Home Manager. It already
gets the shared desktop, shortcuts, idle lock and notifications. For another
existing account, set `home-manager.users.<login>.home.stateVersion` to its
initial Home Manager release. Account names and home directories come from NixOS.

To customise one account, copy [home.nix](home.nix) or a reviewed Home Manager
profile into `/etc/nixos/home.nix` as root. Keep the account's original
`home.stateVersion` in the file. In the workstation starter, **replace** the
`home-manager.users.${user}.home.stateVersion` line with:

```nix
home-manager.users.${user} = ./home.nix;
```

The platform imports [shared Home Manager defaults](modules/desktop/home.nix)
for each enrolled user. Nix merges these with that user's profile at build
time. An ordinary setting in the profile takes priority over `lib.mkDefault`.
For example, replace the `home.packages` example and add two preferences:

```nix
home.packages = [ pkgs.jq ];
programs.foot.settings.main.pad = "6x6";
programs.herdr.settings.keys.prefix = "ctrl+b";
```

The next rebuild adds `jq`, changes Foot padding and sets the Herdr prefix
to Ctrl+B for this account. The other [Herdr settings](modules/desktop/herdr.toml)
still come from the platform, including the `prefix+h` and `prefix+v` splits.
Home Manager writes one merged `~/.config/herdr/config.toml`. Other accounts
keep Ctrl+Space. To follow the platform prefix again, remove just the
`programs.herdr.settings.keys.prefix` line and rebuild. Leave the generated
file to Home Manager.

NixOS supplies tmux and `/etc/tmux.conf`. Home Manager writes each enrolled
user's `~/.config/tmux/tmux.conf`, inheriting the machine's settings. This
example changes tmux scrollback and sets the folder picker and right-hand
tool for [both terminal layouts](README.md#terminal-workspaces):

```nix
programs.tmux.historyLimit = 10000;
home.sessionVariables = {
  PROJECTS_DIR = "${config.home.homeDirectory}/Documents";
  DEV_LAYOUT_TOOL = "top";
};
```

Log in again and start fresh sessions for changes to the environment.
`EDITOR` selects the editor. Use single executable names for the editor
and tool. Removing the preferences restores the active directory and Bottom.

Use `programs.tmux.plugins` for Nixpkgs plugins. Move any existing user
bindings into `programs.tmux.extraConfig` before switching. Assigning a
separate `xdg.configFile."tmux/tmux.conf".source` would replace the
generated file, including the plugin commands. Use `bind -N "Description"`
to include a tmux binding in shortcut search. Personal Herdr commands in
`programs.herdr.settings.keys.command` append to the shared list; give each
one a `description` for the menu.

Home Manager writes `~/.config/opencode/opencode.json`. Before adopting the
defaults, move any existing file to a safe backup location and copy non-secret
preferences into `programs.opencode.settings`. Check `opencode.jsonc` too,
as it can override the generated file. Keep credentials out of Nix. To omit
the package, its settings and the `c` alias, set `programs.opencode.enable = false;`
in the account's profile.

Home Manager supplies a small `~/.config/niri/config.kdl`. If you already
have a hand-written file there, move your settings into the profile before
switching. To override `xdg.configFile."niri/config.kdl".text`, start with:

```kdl
include "/etc/niri/config.kdl"
include optional=true "monitor.kdl"
```

Put personal `binds` after the includes to retain the other shared keys.
Leave `monitor.kdl` writable for the display editor. For a personal keyboard
override, add `input { keyboard { xkb { layout "de"; }; }; }` after the
includes. Otherwise Niri follows the [machine layouts](modules/recipes.md#keyboard-layouts).
Log out and back in after first switching to the user file.

To return to the standard desktop, restore the original state-version line
and rebuild. Personal files should be local, root-owned copies: the
unattended updater evaluates them as part of the system.

## Changing an installed system

Keep the machine's `configuration.nix`, `disk-config.nix`, hardware scan and
personal profiles. The shared platform lives in `modules/`.

### Optional configuration updates from Git

For repeat updates, [enrol signed releases](modules/recipes.md#configuration-updates)
once per machine. This requires a trusted public signing key and a confirmed
starting tag for each registered repository. Leave Git updates off until
these are available. The daily NixOS upgrade works independently.

**Migrating from branch updates:** stop using the old Git updater. First
install the reviewed `modules/` using the [manual steps](#manual-changes-and-migration).
Move the old shallow repository aside for recovery, then enrol in a fresh
repository. Booting an older generation can restore the old updater; avoid
Git updates from those generations.

**Super+U → Update everything** includes these sources. To check just Git,
use **Update configuration only** or `nixos-update-config`.
The machine fetches stable release tags into a root-only bare Git repository.
The [signature and history checks](SECURITY.md#signed-configuration-releases)
apply independently to the platform and optional personal repository.
Both are staged together. A failed fetch, verification or build leaves
`/etc/nixos` in place. The Git-only action uses the installed channels.

After a successful switch, the printed directory holds the old source.
To undo the change, exchange that directory with `/etc/nixos` using
`sudo mv -T --exchange /etc/nixos-update.XXXXXXXX/previous /etc/nixos`
(use the actual path), then follow the rebuild steps below. Rolling back
only the NixOS generation won't restore configuration files. Neither rollback
moves the accepted release tags backwards. For a lasting fix, publish a
revert in a new [signed release](README.md#developing-and-publishing-releases).

### Manual changes and migration

Without Git access on the target, replace just `modules/` from a fresh
[reviewed archive](#prepare-the-machine). Keep the old directory for rollback.

Existing installations with mounts in `hardware-configuration.nix` can keep
that scan. To adopt Disko on a matching disk, verify partition order,
subvolumes and disk ID, import the configured `./disk-config.nix` and
regenerate the scan with `sudo nixos-generate-config --no-filesystems`
in the same change. Never run `format` on an installed system.

If the machine relies on SSH, review [SSH key ownership](SECURITY.md#ssh-key-ownership)
before switching. Keep a console open and test a second connection.

Build once and check the running system before making that exact build the
boot default:

```sh
sudo nixos-rebuild build
system=$(readlink -f result)
sudo nixos-rebuild test --store-path "$system"
# Check local login, the desktop or server services and any remote access.
sudo nixos-rebuild switch --store-path "$system"
nixos-version --configuration-revision
```

Git stamps the commit into `modules/common.nix` during archive creation.
It identifies the exported platform, not the NixOS channel, machine settings
or personal profiles. A plain checkout shows `Unknown` in the generation list.
If you edit the exported modules locally, set `system.configurationRevision = null;`
in `configuration.nix` to clear the stamp, or supply your own configuration commit.

Restore the previous source if a build fails. The daily updater reads the
saved configuration, including any edits you have yet to activate.

## Where the templates come from

The starters follow the [NixOS 26.11 generator](https://github.com/NixOS/nixpkgs/tree/nixos-26.11/nixos/modules/installer/tools),
[Disko quickstart](https://github.com/nix-community/disko/blob/v1.13.0/docs/quickstart.md)
and [Home Manager 26.11](https://github.com/nix-community/home-manager/tree/release-26.11).
The desktop uses the [Stylix 26.11 NixOS module](https://github.com/nix-community/stylix/blob/release-26.11/doc/src/installation.md#without-flakes).
Run generators in **separate, empty directories** when comparing templates:

| Command | What it writes |
| --- | --- |
| `nixos-generate-config --no-filesystems --dir DIR` (as root) | `configuration.nix`, `hardware-configuration.nix` |
| `nixos-generate-config --no-filesystems --show-hardware-config` (as root) | Hardware module only, written to standard output |
| `home-manager init --no-flake DIR` (with the standalone CLI, as the user) | A commented `home.nix` for that account |
