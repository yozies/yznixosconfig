# NixOS setup recipes

On the desktop, use the arrow keys to scroll, `/` to search and `q` to exit.
These examples use the standard starters. Edit the machine's configuration
with `sudoedit /etc/nixos/configuration.nix`, outside `modules/`. Put Nix
settings inside the outer braces. Add imports to the existing `imports` list.

## Configuration updates

Super+U → Update everything runs the regular NixOS and application update,
then checks Home Manager, Stylix and the latest signed release of each
configured repository. The command is `nixos-update-config --all`. Servers
skip the desktop modules. Daily updates work without Git or signing keys.

Git updates are optional. Leave them off until the publisher has signed a
stable release. Obtain the public SSH release key, its fingerprint and the
current **tag object ID** (40 hex digits). Confirm the fingerprint and ID
independently of the download site. Never copy a private release key here.

### Register a repository

Start a root shell with `sudo -i`. Stop on any error. If upgrading from a
branch-based updater, first install the reviewed new modules manually and
move the old `/var/lib/nixos-config` aside under a unique name for recovery.
Start with a fresh bare repository. It stores the full commit history
leading to each enrolled release. The public platform needs no login.

```sh
mkdir -m 700 /var/lib/nixos-config
cd /var/lib/nixos-config
git init --bare --object-format=sha1
git remote add platform https://github.com/yozies/yznixosconfig.git
```

### Enrol a release

Save the single public key as `/root/platform.pub`. Substitute the confirmed
tag object ID. Compare the displayed fingerprint with the trusted one before
continuing.

```sh
cd /var/lib/nixos-config
remote=platform
tag=REPLACE_WITH_FULL_TAG_OBJECT_ID
ssh-keygen -lf "/root/$remote.pub"
```

Create a separate OpenSSH allowed-signers file for this source:

```sh
(
  set -Ceu
  umask 077
  read -r type key _ <<< "$(cat "/root/$remote.pub")"
  printf '%s namespaces="git" %s %s\n' "$remote" "$type" "$key" > "$remote.allowed_signers"
)
```

Verify the latest release against both the key and the confirmed ID:

```sh
nixos-update-config --enrol "$remote" "$tag"
```

This establishes the oldest acceptable release without changing the system.
It refuses to reset an existing record. If a newer release appeared during
setup, confirm its ID independently before retrying the last command.

### Optional private profile

Skip this section to keep the personal profile local. Only register a
repository if the machine already imports `./personal/hosts/development`
and the separately signed release contains `home/` and `hosts/development/`.
Create a read-only deploy key for this machine. Use it only for downloads.

```sh
install -d -m 700 ~/.ssh
ssh-keygen -t ed25519 -f ~/.ssh/personal-github
cat ~/.ssh/personal-github.pub
```

Add only this public key to the personal repository under Settings → Deploy
keys. Leave write access off. Add this alias to root's SSH config once:

```sh
cat >> ~/.ssh/config <<'EOF'
Host personal-github
  HostName github.com
  User git
  IdentityFile ~/.ssh/personal-github
  IdentitiesOnly yes
EOF
```

Replace `OWNER/REPOSITORY` below. Compare the first connection's host key with
https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/githubs-ssh-key-fingerprints
before accepting it.

```sh
cd /var/lib/nixos-config
git remote add personal personal-github:OWNER/REPOSITORY.git
```

Repeat [Enrol a release](#enrol-a-release) using `remote=personal`,
`/root/personal.pub` and the private repository's own release ID.
Both sources must verify before the updater will build.

### Review and apply

Type `exit`, then choose Update everything. To fetch just the repositories,
choose Update configuration only or run `nixos-update-config`.
Check the displayed releases and commit IDs. If verification fails, stop
and investigate. Preserve the trusted keys and accepted releases.
Press `q` to leave the diff.
Review local changes carefully: the update replaces `modules/` and, only
with the personal remote, `personal/home/` and `personal/hosts/development/`.
Machine settings, hardware and disk selection stay local.

The first `y` builds and tests changes as root. Check the running system,
then answer `y` within five minutes to keep it. Declining or timing out
cancels the trial and keeps the regular software update. Save the printed
path to the old files.

## Personal configuration

The workstation already has Home Manager. To retrieve a private profile,
use Setup → Sign in to GitHub, then `gh repo clone OWNER/REPOSITORY` as
your normal user. Review the files and follow the profile's installation
instructions. Your login is separate from the machine's update keys.

To change just one preference for the first account, add a line next to
its `home.stateVersion`:

```nix
home-manager.users.${user}.programs.foot.settings.main.pad = "6x6";
```

For more settings, create `/etc/nixos/home.nix` with `sudoedit` and move
the preferences there, or edit the existing profile. Keep your original
Home Manager state version.

```nix
{ pkgs, ... }:
{
  home.stateVersion = "26.11";
  home.packages = [ pkgs.jq ];
  programs.foot.settings.main.pad = "6x6";
  programs.herdr.settings.keys.prefix = "ctrl+b";
  programs.tmux.historyLimit = 10000;
}
```

In `configuration.nix`, replace the `home-manager.users.${user}.home.stateVersion`
line with `home-manager.users.${user} = ./home.nix;`. Keep both files owned
by root. Build and apply from your home directory:

```sh
sudo nixos-rebuild build
system=$(readlink -f result)
sudo nixos-rebuild test --store-path "$system"
```

Open a new terminal to see the change. In a running tmux session use
**Ctrl+Space**, then **q**, to reload the machine and user settings.
If satisfied, make that build permanent:

```sh
sudo nixos-rebuild switch --store-path "$system"
```

Use the same commands after the other recipes. The automatic updater also
reads saved edits, so restore rejected changes promptly. No separate Home
Manager command is needed.

### Terminal shortcuts

Use Super+Alt+Enter for tmux and Super+Ctrl+Enter for Herdr. Replace Enter
with K to search that tool's shortcuts. In either tool press Ctrl+Space,
release it, then use `j` to choose a folder, Alt+D to open a development
layout or `u` to run Update everything in a new window or tab.

Run `tdl` in tmux or `hdl` in Herdr to split the current pane instead.
The layout uses `EDITOR`, Bottom and a shell. To change the folder picker
and right-hand tool for one account, add to its Home Manager profile:

```nix
home.sessionVariables = {
  PROJECTS_DIR = "$HOME/Projects";
  DEV_LAYOUT_TOOL = "top";
};
```

After rebuilding, log in again and start fresh sessions. If the folder
doesn't exist the picker uses the current directory.

### OpenCode

In a trusted project use `c` in Bash, `tdl c` in tmux or `hdl c` in Herdr.
Check the provider before sending a prompt. It can receive project files and
tool output. Use **Allow once** when approving a command, edit or external
directory. Keep administrative credentials in a separate account.

To omit OpenCode and `c` for the starter account, add to `configuration.nix`:

```nix
home-manager.users.${user}.programs.opencode.enable = false;
```

If the account uses `home.nix`, put `programs.opencode.enable = false;`
there. Close any OpenCode clients and run `opencode service stop` as that
user before rebuilding. Start a fresh shell. Existing session data and
credentials remain in the user's home directory.

## Applications

Try a package in a temporary shell. Type `exit` to leave it.

```sh
nix-shell -p jq
```

To keep it for one user, use `home.packages` above. For a machine-wide
installation, put the following in `/etc/nixos/applications.nix`, add
`./applications.nix` to `imports` and rebuild:

```nix
{ pkgs, ... }: { environment.systemPackages = [ pkgs.jq ]; }
```

## Full security audit

Select **Super+D → Security → Full security audit**. Lynis runs only on
request. It shows progress, findings and a hardening index. On either role:

```sh
sudo -i lynis audit system
```

**Last security audit** shows the date, check count, warnings and suggestions
from the report. It flags an interrupted run rather than showing partial
results. To review the findings or search the detailed log:

```sh
sudo -i lynis-findings
sudo cat /var/log/lynis.log | less
```

Starting another audit replaces `/var/log/lynis.log` and the machine-readable
`/var/log/lynis-report.dat`. Review relevant warnings before changing NixOS
settings. Some checks assume other distributions' paths and package managers.

## Keyboard layouts

Niri uses the machine's XKB layouts. Set one or more in `configuration.nix`:

```nix
services.xserver.xkb.layout = "gb,de";
```

Rebuild and log back in. Setup → Keyboard layout now cycles between
British and German. Use just `"gb"` to return to a single layout.
The console and disk unlock use `console.keyMap` separately (default `"uk"`).
To look up more codes, run `nix-shell -p libxkbcommon --run 'xkbcli list' | less`.

## Desktop preferences

For a permanent wallpaper, copy a non-private image and add `stylix.image`
to the machine settings. It will be stored in the Nix store.

```sh
sudo install -m 644 ~/Pictures/wallpaper.jpg /etc/nixos/wallpaper.jpg
```

```nix
stylix.image = ./wallpaper.jpg;
```

## Bluetooth

To use Bluetooth on an equipped workstation, add these lines and rebuild:

```nix
hardware.bluetooth.enable = true;
hardware.bluetooth.powerOnBoot = false;
```

Open Setup → Bluetooth again. Use Bluetui to power the adapter and pair
devices. Press `?` for help. Remove the settings and rebuild to disable it.

## Backups

Backups are off by default. First provision a separate Restic repository for
this machine, agree retention with the storage administrator and keep recovery
credentials offline. Use an authenticated destination with append-only access
where possible. With a repository ready, create two root-only files:

```sh
sudo install -d -m 700 /var/lib/restic-client
sudoedit /var/lib/restic-client/repository /var/lib/restic-client/password
sudo chmod 600 /var/lib/restic-client/{repository,password}
```

Put the repository URL in `repository` and its encryption password in
`password`. Keep secrets out of Nix. Add `./modules/backups.nix` to `imports`
and rebuild to enable daily backups of `/etc/nixos` and `/home`. Add extra
filesystems and nested subvolumes separately. Test the first snapshot:

```sh
sudo systemctl start restic-backups-machine.service
sudo restic-machine snapshots
restore=$(sudo mktemp -d /var/tmp/restic-restore.XXXXXXXX)
sudo restic-machine restore latest --include /etc/nixos --target "$restore" --verify
sudo ls -la "$restore/etc/nixos"
```

## Adding a user

To add a regular account, substitute its login for `alex` in both steps.
Omit the Home Manager line on a server.

```nix
users.users.alex.isNormalUser = true;
home-manager.users.alex.home.stateVersion = "26.11";
```

Rebuild, then set the password with `sudo passwd alex`. Only administrators
need the `wheel` group.

## Additional encrypted disks

For an existing, separately encrypted LUKS2 disk with an ext4 filesystem,
use `lsblk -f` to find the outer `crypto_LUKS` UUID. Check the recovery
passphrase and substitute the actual UUID below. This adds an unlock prompt
at boot. The disk must be connected.

```nix
boot.initrd.luks.devices.data.device = "/dev/disk/by-uuid/REPLACE-ME";
fileSystems."/srv/data" = {
  device = "/dev/mapper/data";
  fsType = "ext4";
};
```

Rebuild and reboot at the console. Check `findmnt /srv/data`.

## Recovery and rollback

If the system boots, inspect generations and switch back if needed:

```sh
sudo nixos-rebuild list-generations
sudo nixos-rebuild switch --rollback
```

If it fails to boot, choose an older generation in Limine and unlock the disk.
Correct `/etc/nixos` before the next automatic update. A rollback does not
restore local files or data, and can re-enable previously authorised SSH keys.
If Limine itself is unavailable, use trusted live media accepted by the
firmware. The [offline boot repair](../RECOVERY.md#repair-boot) procedure
requires `nixos-enter`.
