# NixOS setup recipes

In `less`, press `/` to search and `q` to close. Edit the machine with
`sudoedit /etc/nixos/configuration.nix`. Put settings inside the outer
braces and add imports to the existing list. Back up the original files
and pause `nixos-upgrade.timer` while editing. Wait for running upgrades.

## Personal configuration

The workstation starter already manages the local administrator's desktop.
To add another account, replace `alex` with the desired login. Omit the
Home Manager line on Server. After switching, run `sudo passwd alex`.

```nix
users.users.alex.isNormalUser = true;
home-manager.users.alex.home.stateVersion = "26.11";
```

For one machine-wide package, add `./applications.nix` to `imports` and
create `/etc/nixos/applications.nix` containing:

```nix
{ pkgs, ... }: { environment.systemPackages = [ pkgs.jq ]; }
```

For personal settings, replace the starter's `home-manager.users.${user}.home.stateVersion`
line with `home-manager.users.${user} = ./home.nix;`. Example `/etc/nixos/home.nix`:

```nix
{ config, pkgs, ... }:
{
  home.stateVersion = "26.11"; # Keep the account's original version.
  home.packages = [ pkgs.jq ];
  programs.foot.settings.main.pad = "6x6";
  programs.herdr.settings.keys.prefix = "ctrl+b";
  programs.tmux.historyLimit = 10000;
  programs.opencode.enable = false; # Omit OpenCode, c and the Herdr plugin.
  home.sessionVariables.PROJECTS_DIR = "${config.home.homeDirectory}/Projects";
}
```

Keep profiles local and root-owned. Review any private modules before
importing them. Back up conflicting dotfiles first. Run `sudo nixos-rebuild test`
to try a change and `sudo nixos-rebuild switch` to keep it. Otherwise restore
the files and reboot. Resume with `sudo systemctl start nixos-upgrade.timer`.

### Separate workstation logins

Keep `user` as the everyday login. Add an administrator to `configuration.nix`:

```nix
users.users.admin = {
  isNormalUser = true;
  extraGroups = [ "wheel" ];
};
```

**On an existing machine**, keep your current privileges for the first
`sudo nixos-rebuild switch`. Set a distinct password with `sudo passwd admin`.
Log out, sign in as `admin` on a text console and verify `sudo whoami`
returns `root` before proceeding. Older boot generations can restore the
everyday account's former privileges.

Remove the starter's `extraGroups` setting from the everyday account. Keep its
Home Manager settings. Add a second everyday login as above if needed.
Install or switch, then reboot to clear old group memberships. Check `id`:
everyday users should have neither `wheel` nor `networkmanager`. They can
still manage their own network connections from the desktop.

For maintenance, log out with **Super+Shift+E**, press **Ctrl+Alt+F2**
and sign in as `admin`. Run `exit`, then press **Alt+F1** to return.
Reserve the administrator password for the console. Desktop authentication
prompts and graphical login are still possible. The administrator above
has no Home Manager desktop, so Niri would lack the automatic screen lock.

On a shared machine where detached work should end at logout, optionally add:

```nix
services.logind.settings.Login = {
  KillUserProcesses = true;
  UserStopDelaySec = 0;
};
```

Reboot to apply. This affects all users, including detached tmux jobs.
It does not prevent simultaneous logins.

If `gvfsd-fuse` crashes during Home Manager activation before login,
limit GIO to local files for the affected service. For `operator`, set
`systemd.services.home-manager-operator.environment.GIO_USE_VFS = "local";`.
This leaves desktop drive access unchanged.

### Share applications between accounts

For two everyday users, replace their inline Home Manager settings with:

```nix
home-manager.users.${user} = ./home.nix;
home-manager.users.alex = ./alex.nix;
```

Keep `home.stateVersion` and personal settings in each file. Add
`imports = [ ./team.nix ];` to both. Example `/etc/nixos/team.nix`:

```nix
{ programs.chromium.enable = true; }
```

Review the team's module and install a root-owned local copy before rebuilding.
Each user gets their own browser profile. Keep secrets out of Nix files.

## Wallpaper

For this session: `wpaperctl set "$HOME/Pictures/wallpaper.jpg"`.
For a permanent wallpaper, copy a non-private image to `/etc/nixos/wallpaper.jpg`
and add this to `home.nix`. Anyone can read it in the Nix store.

```nix
services.wpaperd.settings.any.path = "${./wallpaper.jpg}";
```

## Keyboard layouts

```nix
services.xserver.xkb.layout = "gb,de";
```

Log in again. Setup → Keyboard layout cycles between configured layouts.
The console and disk unlock use `console.keyMap` separately.

## Bluetooth

```nix
hardware.bluetooth.enable = true;
hardware.bluetooth.powerOnBoot = false;
```

After switching, open Setup → Bluetooth and use Bluetui to pair devices.

## Additional encrypted disks

For an existing LUKS2 disk with an ext4 filesystem, use the outer
`crypto_LUKS` UUID from `lsblk -f`. Expect another unlock prompt at boot.

```nix
boot.initrd.luks.devices.data.device = "/dev/disk/by-uuid/REPLACE-ME";
fileSystems."/srv/data" = { device = "/dev/mapper/data"; fsType = "ext4"; };
```

## Backups

Optional: provision an encrypted Restic repository and separate recovery
credentials first. Put its URL in `/var/lib/restic-client/repository` and
password in `/var/lib/restic-client/password` (root-owned directory mode
0700, files 0600). Add `./modules/backups.nix` to the machine's imports.
The daily job backs up `/etc/nixos` and `/home`, excluding user caches.
Add nested subvolumes and other filesystems explicitly. Manage retention
on the destination. Test a restore before relying on it:

```sh
sudo systemctl start restic-backups-machine.service
sudo restic-machine snapshots
restore=$(sudo mktemp -d /var/tmp/restic-restore.XXXXXXXX)
sudo restic-machine restore latest --include /etc/nixos --target "$restore" --verify
sudo ls -la "$restore/etc/nixos"
```
