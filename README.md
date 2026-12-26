# yznixosconfig

NixOS 26.11 configurations for a Niri Wayland workstation or a headless server.
Both use a manually unlocked LUKS2 disk, Btrfs, signed Limine and daily
[updates](#updates-and-recovery) with manual reboots. Each machine owns
its hardware, accounts, policy and `/etc/nixos` configuration. Daily updates
use root's channels and need no Git checkout or GitHub credentials.
All four machine types can opt into [signed configuration releases](modules/recipes.md#configuration-updates).

## Install

Start with a [disposable VM](tests/README.md) or a **blank disk** on an
x86-64 UEFI machine. Review the [security boundaries](SECURITY.md) first,
including the firmware enrolment procedure and OpenCode's access to files.
The role names describe configuration choices. Assess them against your
own requirements before using a machine for privileged work.

Use the standard NixOS **26.11 UEFI** installer or [build one USB image](INSTALL.md#single-usb-image)
with the configuration and guide included. The [installation guide](INSTALL.md)
has copyable commands for each step:

1. [Bring the platform archive](INSTALL.md#prepare-the-machine),
   [set up channels](INSTALL.md#channel-setup) and
   [prepare a blank disk with Disko](INSTALL.md#prepare-the-disk).
2. [Copy a starter](INSTALL.md#configure-the-machine) from the table below.
   `nixos-generate-config --no-filesystems` adds the hardware scan. Edit `configuration.nix`
   for the hostname, administrator, region and policy.
3. [Install and sign](INSTALL.md#install-and-sign)
   with `nixos-install` and `sbctl`, then [enrol Secure Boot](INSTALL.md#enrol-and-boot).

Both roles start with SSH off.

For a failed update, try an older generation in Limine first. The custom
installer includes the [offline repair guide](RECOVERY.md) under `rescue`.
The ISO is unsigned. For machines enforcing Secure Boot, test trusted
live media with the machine's existing firmware keys.

| Machine | Starter for `/etc/nixos/configuration.nix` | Additional import |
| --- | --- | --- |
| Enterprise Access Workstation (EAW) | [configuration.nix](configuration.nix) | None |
| Specialized Access Workstation (SAW) | [configuration.nix](configuration.nix) | [Specialized](modules/security/specialized.nix) |
| Privileged Access Workstation (PAW) | [configuration.nix](configuration.nix) | [Privileged](modules/security/privileged.nix), which includes Specialized |
| Headless server (SRV) | [server-configuration.nix](server-configuration.nix) | None |

The workstation includes the full desktop and update notifications.
[Personal applications and settings](INSTALL.md#personal-settings) are
optional. The server uses only the NixOS channel. See the
[security policies](SECURITY.md) for the controls and limits of each role.

Both roles use ZRAM for compressed swap in memory. You can add
[encrypted disk swap](INSTALL.md#optional-disk-swap) to an individual machine
later without repartitioning.

[Encrypted backups](INSTALL.md#optional-backups) are opt-in on both roles.
The starters have no backup destination or scheduled backup job.

## Where to make changes

**[Copy-and-paste recipes](modules/recipes.md):**
[users](modules/recipes.md#adding-a-user), [applications](modules/recipes.md#applications),
[personal configuration](modules/recipes.md#personal-configuration),
[keyboards](modules/recipes.md#keyboard-layouts),
[desktop preferences](modules/recipes.md#desktop-preferences),
[Bluetooth](modules/recipes.md#bluetooth), [additional disks](modules/recipes.md#additional-encrypted-disks),
[backups](modules/recipes.md#backups) and [rollback](modules/recipes.md#recovery-and-rollback).
An installed machine has a local copy at `/etc/nixos/modules/recipes.md`.

| File | Responsibility |
| --- | --- |
| `/etc/nixos/configuration.nix` | Machine name, accounts, imports, network and services |
| [disk-config.nix](disk-config.nix) | Machine's whole-disk ID for installation and boot |
| [modules/disk.nix](modules/disk.nix) | Pinned Disko module, EFI partition, LUKS2 and Btrfs mounts |
| `/etc/nixos/hardware-configuration.nix` | Generated hardware drivers and platform |
| [home.nix](home.nix) | Optional starter for one user's packages, scripts and dotfiles |
| [modules/common.nix](modules/common.nix) | Platform revision, locale defaults, Git, [Enterprise baseline](modules/security/baseline.nix) and [automatic updates](modules/updates.nix) |
| [modules/security/secure-boot.nix](modules/security/secure-boot.nix) | Mandatory signed Limine bootloader |
| [modules/security/storage.nix](modules/security/storage.nix) | Encrypted filesystems, manual unlock and swap policy |
| [modules/security/lynis.nix](modules/security/lynis.nix) | On-demand Lynis audit and previous findings on both roles |
| [modules/workstation.nix](modules/workstation.nix) | NetworkManager, desktop, Home Manager and retained desktop modules |
| [modules/backups.nix](modules/backups.nix) | Optional daily Restic backup and repository check |
| [modules/desktop](modules/desktop) | Niri, Ashell, COSMIC Files, Firefox, default applications, storage, login and audio |
| [modules/desktop/desktop-copy.sh](modules/desktop/desktop-copy.sh) | Copy a screen colour or text from a selected region |
| [modules/desktop/launcher.nix](modules/desktop/launcher.nix) and [menus](modules/desktop/menus) | Walker search, Elephant providers and desktop actions |
| [modules/desktop/menus/setup.nix](modules/desktop/menus/setup.nix) | Setup actions and local recipes selected from the machine settings |
| [modules/desktop/desktop-session.sh](modules/desktop/desktop-session.sh) | Confirm logout, restart or shutdown |
| [modules/desktop/security.sh](modules/desktop/security.sh) | Live security checks and service isolation scores in Walker |
| [modules/desktop/updates.sh](modules/desktop/updates.sh) | Walker menu for software and configuration updates |
| [modules/update-config.sh](modules/update-config.sh) | Full update, signed Git releases and trial activation |
| [modules/desktop/theme.nix](modules/desktop/theme.nix) | Tokyo Night palette, wallpaper, fonts, icons, cursor and Niri colours |
| [modules/desktop/home.nix](modules/desktop/home.nix) | Ashell layout, shell and terminal tools, idle locking, standard folders and Stylix targets |
| [tmux.conf](modules/desktop/tmux.conf) and [herdr.toml](modules/desktop/herdr.toml) | Shared workstation terminal controls and status bars |
| [modules/desktop/notifications.nix](modules/desktop/notifications.nix) | Failed or overdue update alerts and reboot reminders |

The [installation guide](INSTALL.md) describes the upstream generators.
Use `nixos-rebuild` for system **and** user changes. There is no separate
`home-manager switch` step.

## Local checks

From the checkout on NixOS, run the [checks](tests/check.sh) as an ordinary
user with Git and the [channels for that role](INSTALL.md#channel-setup) installed:

```sh
./tests/check.sh server
./tests/check.sh workstation
```

From a host without Nix, [run the same checks over SSH](tests/README.md#remote-checks).

Each command builds the starter from a temporary Git archive of the working
modules, then builds a second configuration with SSH enabled and a disposable
public key. It verifies revision reporting and administrator-managed SSH
access. The checks use a generic virtual hardware profile, build Disko's
scripts and verify offline source retention. They never activate a system
or format a disk.
The server check exposes only NixOS to the evaluation. It also checks the
installer configuration and its offline tools without building the ISO.
The workstation check validates Niri, Foot, tmux, Herdr and shortcut search.
It checks that `tdl` and `hdl` reject tools missing from the account's `PATH`
before opening any panes.
It checks OpenCode's defaults and per-account opt-out without calling a model.
It searches apps, actions and emoji through a private Elephant instance and
resolves default applications with `xdg-mime`. It checks that the system retains Stylix's
locked Nixpkgs source and colour schemes. It rebuilds
with the automatic updater's flags against broken desktop channels and
evaluates both dedicated policies and a two-user desktop with one personal profile.

Both evaluate optional disk swap and Restic with an additional data disk,
without running a backup. They reject unsafe configurations and exercise
the update scripts in a Nix sandbox with simulated outages, a stalled
download, a revision mismatch, delayed alerts and recovery. Disposable
repositories and SSH keys test [release verification and rollback](tests/README.md#signed-releases).
Builds may need to download dependencies. Use the
[boot checks](tests/README.md#boot-checks-and-recovery) to verify actual
disk unlock and firmware enforcement.

## Developing and publishing releases

Keep the workstation on its usual NixOS channel. Edit a separate Git checkout
on any branch and run the [local checks](#local-checks) or send the working
files to a [test machine](tests/README.md#remote-checks). You can test edits
before committing. To try a desktop change interactively, use a disposable
VM. Pushing a branch or merging a pull request leaves installed machines on
their current configuration.

Only a release maintainer needs a signing key. Use a dedicated SSH key for
each repository, separate from login, deploy and Secure Boot keys. A password
manager with an SSH agent can keep the private key in its vault. Enable
approval for signing and export just the public key to the path below.

After reviewing and testing the final commit on `main`, check that the
working tree is clean, the commit matches the one you tested and the tagger
identity is suitable for publication:

```sh
git status --short
git var GIT_COMMITTER_IDENT
git log -1
pub="$HOME/.ssh/platform-release.pub"
ssh-keygen -lf "$pub"
```

Choose a new `vMAJOR.MINOR.PATCH` version. Sign one annotated tag on the
tested commit. These options apply only to this command. Ordinary commits
and pull requests need no release signature.

```sh
version=v1.0.0
revision=$(git rev-parse --verify 'HEAD^{commit}')
git -c gpg.format=ssh -c user.signingkey="$pub" tag -s "$version" "$revision" -m "Release $version"
git rev-parse --verify "refs/tags/$version"
```

Stop if signing fails. After confirming the tag, publish it explicitly:

```sh
git push origin "refs/tags/$version"
```

Provide the public key, its fingerprint, the version and the full **tag
object ID** printed above to machine owners through an independently trusted
channel. The commit ID is different. Never move or reuse a published tag.
For a correction, commit the fix or revert and sign a higher version.
The [updater](SECURITY.md#signed-configuration-releases) ignores prereleases
such as `v1.1.0-rc.1` and follows no development branch.

## Desktop theme

Stylix shares Tokyo Night Dark, Inter, JetBrains Mono, Papirus Dark and
Bibata Modern Ice with Home Manager. Niri reads the same colours and cursor
from the generated `/etc/niri/config.kdl`. The native shortcuts live in
[modules/desktop/config.kdl](modules/desktop/config.kdl).

`wpaperd` displays [Winding Road](https://github.com/omacom/omarchy-themes-backgrounds/blob/d6d0d28ec23b4978d057314b9e3a9e1a7b7be507/tokyo-night/1-winding-road.webp).
To change it, set `stylix.image` to a local path or another verified download.
The palette is independent of the wallpaper. Log out and back in after
changing fonts or toolkit settings so running applications pick them up.

## Desktop controls

Niri uses **Super** (the Windows key) as `Mod`. The default keyboard
layout is UK. Set `services.xserver.xkb.layout` for another desktop layout.
Press **Super+K** for Niri's shortcut guide. The bindings follow
[Omarchy](#upstream-references) where the workstation has a matching action.

Press **Super+D** or click **☰** on the left of the Ashell bar to open
Walker. Browse with the arrow keys and Enter, or start typing to search
installed applications and actions across all menus. For example, `text`
finds both COSMIC Text Editor and **Capture → Copy text from screen (OCR)**.

In **Capture**, **Tools**, **Setup** and **System**, typing filters the current menu.
**Esc** goes up one level and keeps filtering local to that menu. Press
**Super+D** from any of these menus to return to global search. **Esc** at
the top level closes Walker. **Super+Ctrl+E** opens a separate search for
symbols and emoji.

| Shortcut | Action |
| --- | --- |
| Super+Enter | Open Foot in the active terminal directory |
| Super+Alt+Enter | Start or attach to the [tmux](#terminal-workspaces) **Work** session |
| Super+Ctrl+Enter | Open [Herdr](#terminal-workspaces) in Foot or focus its existing window |
| Super+Alt+K / Super+Ctrl+K | Search tmux / Herdr shortcuts |
| Super+D | Main menu and global search |
| Super+Alt+Space | Search applications only |
| Super+Ctrl+C | Open the Capture menu |
| Super+Shift+F or Super+E | Open COSMIC Files |
| Super+Alt+Shift+F | Open COSMIC Files in the active terminal directory |
| Super+Shift+Enter, Super+Shift+B or Super+B | Open Firefox |
| Super+Shift+Alt+B | Open a private Firefox window |
| Super+Shift+N / Super+Shift+Q | Open COSMIC Text Editor / Calculator |
| Super+Shift+T | Monitor system activity in Bottom |
| Super+U | Open System Updates |
| Super+Esc | Open the System menu |
| Super+Ctrl+L or Super+Shift+L | Lock the screen |
| Super+Shift+E | Log out (Enter to confirm, Esc to cancel) |
| Super+Space / Super+Shift+Space | Toggle overview / Ashell bar |
| Super+K or Super+Shift+/ | Show shortcuts |
| Print / Ctrl+Print / Alt+Print | Select a region / capture the screen / capture the focused window |
| Super+Ctrl+Print | Drag over English text to copy it using local OCR |
| Super+Print | Click a colour to copy its hex code, e.g. `#7aa2f7` |
| Super+Ctrl+E | Search emoji by name and press Enter to copy |

**Super+Ctrl+Alt+C** also starts region capture. Niri copies regular
screenshots to the clipboard and saves them in `~/Pictures/Screenshots`.
Text capture sends the selected region directly to Tesseract without
saving the image. Press Esc to cancel a picker and keep the clipboard.

Ashell handles volume, mute, microphone mute and brightness keys. Brightness
needs a hardware backlight. Media keys control compatible players through
`playerctl`.

Swayidle locks the desktop after **10 minutes** of inactivity and before
sleep. Click the clock for the calendar, or use Ashell's settings to lock
the screen or end the session. Both Ashell and Walker ask before logging
out, restarting or shutting down. Logging out ends just the desktop session
and keeps SSH sessions open. Soteria handles graphical Polkit prompts.

### Setup

Open **Super+D → Setup** after login. Search for a task directly from
**Super+D**, for example `wifi`, `microphone`, `display` or `xkb`.

| Menu item | What it does |
| --- | --- |
| Appearance | Choose a wallpaper for this session. [Set a permanent wallpaper](modules/recipes.md#desktop-preferences) with Stylix. |
| Network settings | Open NetworkManager's `nmtui` for wired and wireless connections. |
| Audio mixer | Open Wiremix for PipeWire streams, speakers and microphones. |
| Displays | Arrange, rotate and scale monitors with `nwg-displays`. Confirm the new layout or wait for automatic restoration. |
| Keyboard layout | Cycle the [configured layouts](modules/recipes.md#keyboard-layouts) with Niri, or open the setup guide when only one is configured. |
| Bluetooth | Open the local setup guide, or Bluetui when the host enables Bluetooth. |
| Backups | Read the setup guide, or check the schedule on a machine with backups configured. |
| Sign in to GitHub | Start GitHub CLI's browser login for your account. Git uses `gh` for GitHub HTTPS access. |
| Personal configuration | Browse the local recipes for Home Manager, applications and other machine settings. Press `q` to exit. |

Display preferences are saved for the current user. Niri loads them
alongside the [shared shortcuts](INSTALL.md#personal-settings). If
**Apply** is out of view in Displays, press **Super+Alt+F** to widen the column.

### Security

Open **Super+D → Security**, or search for `secure boot`, `luks` or `firewall`.
One screen shows Secure Boot, root encryption, the firewall service, daily
updates, incoming SSH and TPM 2.0 support. Checks run locally when you open
the menu. They need no password.

Press **Enter** on a row for details. **System updates** opens the update
menu with the last successful run. **Service isolation** shows systemd's
per-service [exposure scores](SECURITY.md#checking-a-running-machine).

**Full security audit** runs Lynis in Foot using `sudo`. Once there's a
report, **Last security audit** reopens the warnings and suggestions without
scanning again. Both actions use the machine's normal administrator privileges.
See the [audit recipe](modules/recipes.md#full-security-audit) for server commands.

### Windows and workspaces

Niri leaves an 8 px gap around tiles and ignores initial requests to open
maximised to the edges. This rule applies when a window opens. If a window
already fills the area below the bar, press **Super+M** to restore it.

| Shortcut | Action |
| --- | --- |
| Super+Q or Super+W | Close the focused window |
| Super+Alt+F | Toggle full column width, keeping the gaps |
| Super+M | Toggle edge-to-edge maximisation, keeping the bar |
| Super+F | Toggle fullscreen, covering the bar |
| Super+T / Super+G | Toggle floating / tabbed column |
| Super+Alt+Left or Right | Group or separate windows in that direction |
| Super+Alt+Tab / Super+Alt+Shift+Tab | Cycle forward / back through windows in the column |
| Super+Arrows | Focus a column or window. Up and Down cross workspaces at the edges. |
| Super+Shift+Arrows | Move the column left/right or window up/down |
| Super+R / Super+Shift+R | Cycle column widths forward / backward (⅓, ½, ⅔) |
| Super+Ctrl+Shift+R / Super+Ctrl+R | Cycle the focused window's height in a stack / restore automatic height |
| Super+`-` / Super+`=` or Super+`+` | Narrow / widen the column |
| Super+Ctrl+`-` / Super+Ctrl+`=` or Super+Ctrl+`+` | Decrease / increase the focused window's height in a stack |
| Alt+Tab / Alt+Shift+Tab | Switch recent windows |
| Super+Tab / Super+Shift+Tab / Super+Ctrl+Tab | Next / previous / last used workspace |
| Super+Mouse wheel | Scroll through workspaces |
| Super+1…9 or 0 | Focus workspace 1–10. Add Shift to move the window there. |
| Ctrl+Alt+Tab / Ctrl+Alt+Shift+Tab | Next / previous monitor |
| Super+Ctrl+Shift+Arrows / Super+Alt+Shift+Arrows | Move a window / workspace to another monitor |

On the UK layout, `+` is Shift+`=`. The numeric keypad's `+` and `-` also
work. Niri requests 100 logical pixels per step. Foot centres its character
grid inside the tile with at least 8 px of padding on each side.

Workspace numbers are positions on the focused monitor. Niri keeps an
empty workspace at the end and removes unused ones. A number beyond the
current list selects that last empty workspace.

### Terminal workspaces

In Foot, `t` starts or attaches to the **Work** tmux session and `h` opens
Herdr. A tmux session contains windows; a Herdr workspace contains tabs.
The desktop shortcuts and Walker launchers start new sessions in the active
Foot shell or pane's directory, falling back to your home directory.
New splits follow the current directory. Returning to an existing session
keeps its working directory.

Use **Super+Alt+K** for tmux or **Super+Ctrl+K** for Herdr, or choose
**Super+D → Tools**. Type `split`, `folder` or `layout` to find the keys.
These menus show the configured shortcuts without starting a session.
An arrow means release the first keys, then press the next ones.

Press **Ctrl+Space**, release it, then press a key in the first column.
tmux also accepts **Ctrl+B** as its prefix.

| After the prefix | Action |
| --- | --- |
| `?` / `q` / `d` | Show shortcuts / reload configuration / detach |
| `h` / `v` | Split below / to the right |
| `z` / `x` | Zoom / close the pane |
| `c` / `r` / `k` | Create / rename / close a window or tab |
| `j` | Pick a subfolder and open it in a new window or tab. Esc cancels. |
| Alt+D | Open the development layout in a new window or tab |
| `u` | Run [Update everything](#updates-and-recovery) in a new window or tab |
| Shift+C / Shift+R / Shift+K | Create / rename / close a session or workspace |
| `[` | Enter copy mode. In tmux, use `v` to select and `y` to copy. |

Without the prefix, **Alt+Enter** splits below, **Alt+Shift+Enter** splits
right and **Alt+Esc** closes the pane. **Ctrl+Alt+Arrows** focus panes;
add **Shift** to resize. **Alt+1…9** or **Alt+Left/Right** switch windows
or tabs, **Alt+Shift+Left/Right** move them, and **Alt+Up/Down** switch
sessions or workspaces.

**Development layout.** In a project directory, run `tdl` in tmux or
`hdl` in Herdr to split the current pane. Both open the editor on the left,
Bottom on the right and a shell below, all in that directory. The default
editor is Nano. To use other tools on the right, pass one or two installed
program names, for example `tdl top` or `hdl btm wiremix`. Two tools stack
vertically. Use **Ctrl+Space → Alt+D** to keep the current pane intact and
open the default layout in a new window or tab.

The folder picker starts in the active directory unless the account sets
[`PROJECTS_DIR`](INSTALL.md#personal-settings) to an existing folder.
In Bash, Herdr names numbered tabs after the directory and follows `cd`.
Rename a tab to give it a fixed label.

In tmux's shortcut popup, type `/` to search and `q` to close. The list
includes annotated personal bindings. Detaching leaves the session running;
standard workstations don't save tmux layouts across reboots.

#### Upstream references

The terminal workflows follow [Omarchy 4.6.2](https://github.com/omacom/omarchy/tree/ce72105dcd52e2708d291c824a55683700d11928).
These links record the behaviour we compared. The workstation uses local
configuration and Nixpkgs packages; the terminal tools run independently of Omarchy.

| Local configuration | Upstream reference |
| --- | --- |
| [tmux](modules/desktop/tmux.conf) and [Herdr](modules/desktop/herdr.toml) | [tmux controls](https://github.com/omacom/omarchy/blob/v4.6.2/config/tmux/tmux.conf) and [Herdr controls](https://github.com/omacom/omarchy/blob/v4.6.2/config/herdr/config.toml) |
| [Development layouts](modules/desktop/terminal-layout.sh) | [tmux functions](https://github.com/omacom/omarchy/blob/v4.6.2/default/bash/fns/tmux) and [Herdr functions](https://github.com/omacom/omarchy/blob/v4.6.2/default/bash/fns/herdr) |
| [Workstation aliases](modules/desktop/default.nix) and [per-account aliases](modules/desktop/home.nix) | [Bash aliases](https://github.com/omacom/omarchy/blob/v4.6.2/default/bash/aliases) |
| [Niri shortcuts](modules/desktop/config.kdl) | [Applications](https://github.com/omacom/omarchy/blob/v4.6.2/default/hypr/bindings/applications.lua) and [utilities](https://github.com/omacom/omarchy/blob/v4.6.2/default/hypr/bindings/utilities.lua) |
| [Foot launcher](modules/desktop/desktop-terminal.sh) | [Terminal](https://github.com/omacom/omarchy/blob/v4.6.2/bin/omarchy-launch-terminal), [tmux](https://github.com/omacom/omarchy/blob/v4.6.2/bin/omarchy-launch-terminal-tmux), [Herdr](https://github.com/omacom/omarchy/blob/v4.6.2/bin/omarchy-launch-terminal-herdr), [active directory](https://github.com/omacom/omarchy/blob/v4.6.2/bin/omarchy-cmd-terminal-cwd) and [file manager](https://github.com/omacom/omarchy/blob/v4.6.2/bin/omarchy-launch-files-cwd) |
| [Walker shortcut search](modules/desktop/terminal-shortcuts.sh) | [tmux shortcuts](https://github.com/omacom/omarchy/blob/v4.6.2/bin/omarchy-menu-tmux-keybindings) and [Herdr shortcuts](https://github.com/omacom/omarchy/blob/v4.6.2/bin/omarchy-menu-herdr-keybindings) |

See [personal settings](INSTALL.md#personal-settings) for per-user changes.

### Shell tools

In an interactive Bash shell, **Ctrl+R** searches command history, **Ctrl+T**
inserts a file path and **Alt+C** changes directory using `fzf`. Run `ff`
to search files with a Bat preview and print the selected path. Use `cd`
normally while Zoxide learns the folders you visit, then `z name` to jump
to one or `zi` to choose interactively.

`bat file` displays a file with syntax highlighting. Eza provides `ls`,
`ll`, `la`, `lla` and `lt` (tree view). Use `command ls` for GNU `ls`.

Other workstation shell aliases: `..`, `...` and `....` move up one, two
or three directories, `open` runs `xdg-open`, `g` runs Git, and
`gcm "message"` commits staged changes.

**OpenCode.** In a trusted project, type `c` to run `opencode` in the current
directory. Use `tdl c` in tmux or `hdl c` in Herdr to open it beside the
editor. `hdl btm c` stacks Bottom and OpenCode on the right. The layouts
recognise `c` explicitly; other tools still need an executable name.

The shortcut leaves out Omarchy's `--auto`. By default OpenCode asks before
shell commands, edits and access outside the project. Review the
[security guidance](SECURITY.md#opencode) before using it on a dedicated
workstation. Administrators can [omit OpenCode for individual accounts](modules/recipes.md#opencode).

### Desktop applications

Press **Super+D** and search for the launcher name below. These applications
run on native Wayland and update with NixOS. File associations are system
defaults; each user can choose a different application.

| Launcher | Use |
| --- | --- |
| COSMIC Files | Browse folders and removable drives |
| Firefox | Open web links and HTML files; downloads go to `~/Downloads` |
| COSMIC Text Editor | Edit text, Markdown and JSON files |
| COSMIC Media Player | Play music and videos, including MP3, MP4 and WebM |
| Image Viewer (Loupe) | View images, including JPEG, PNG, WebP and SVG |
| Document Viewer (Papers) | Read PDF files |
| PeaZip | Open and create archives, including ZIP, 7z and compressed tar files |
| Calculator | Open GNOME Calculator |
| bottom | Monitor processes and resources in Foot (`btm`; press `q` to quit) |

On Enterprise and Specialized desktops, select a removable drive
in the COSMIC Files sidebar to mount it. Use the eject button before
unplugging it. GVfs and UDisks2 handle mounting on demand. Sign out and
back in after first enabling GVfs. The Privileged policy disables this integration.

## Updates and recovery

On workstations, press **Super+U** or find **System Updates** in Walker.
The menu shows the last successful NixOS service run and the next scheduled
run. Opening it doesn't start a download.

- **Update everything** runs the normal NixOS and application update first.
  Then it checks Home Manager, Stylix and signed releases from each enrolled
  repository. Review the changes and try them together.
  Answer `y` within five minutes to keep the trial. A failed download or
  rejected trial leaves the completed software update in place.
- **Update NixOS and applications** runs just the daily service. Foot shows
  live output. Closing Foot leaves that service running. During a run or
  pending retry, the menu offers to follow it instead.
- **Set up configuration updates** opens the [one-time enrolment guide](modules/recipes.md#configuration-updates).
  **Update configuration only** verifies the latest stable releases and
  uses the installed channels.
- **View update log** opens the NixOS service journal. Press `q` to exit.
- **System generations** lists the installed configurations and kernel versions.
- **Package changes** compares the packages and sizes of retained system
  generations. It opens at the latest changes. Scroll up for older updates
  and press `q` to close. A configuration-only change can have an empty diff.

The `nixos-upgrade.timer` on each machine runs daily at **04:40 local time**
(Europe/London by default), plus up to five minutes of jitter. It catches up after a
missed run. On a fresh install, run the service once explicitly.

1. Allow three minutes to refresh root's `nixos` channel, then one minute
   to verify its revision against the published release. Nix can fall back
   to an expired cache during an outage. A timeout, unreachable release or
   mismatched revision stops the update before rebuilding.
2. On workstations, use the Home Manager and Stylix modules from the active
   system generation. The upgrade service keeps both sources in the Nix store
   along with the inputs needed to evaluate the theme. It does not refresh
   desktop channels or pick up untested module downloads.
3. Run `nixos-rebuild switch` with the complete configuration. Both roles
   evaluate the locally retained Disko module for boot and mount settings.
   Rebuilds never run the partitioning scripts. The channel time limits
   don't interrupt a running build or activation.

Systemd retries after ten minutes, with a rate limit of four starts per
hour. An independent check runs 15 minutes after boot and hourly:

- **Unresolved failure:** warn once the first failed attempt is at least
  an hour old. Retries don't reset the clock. The warning normally appears
  between one and two hours after the failure.
- **Overdue update:** warn after 48 hours without success, even if the daily
  timer never ran. The first 48-hour window starts when monitoring is installed.

On workstations, Ashell reports these warnings in the current session or at
the next login. A successful run clears both and resets the failure clock.

The daily rebuild updates NixOS and applications from the same package set,
including applications installed through Home Manager. Use **Update everything**
to refresh the [desktop modules](INSTALL.md#desktop-module-maintenance) too. An incompatible
installed module or local profile can still block a rebuild. Each machine
tracks its own channels, so rebuilding an old commit can use newer packages.

The full update command on either role is `nixos-update-config --all`.
Servers skip the desktop modules. `nixos-update-config` alone checks only
[configuration changes](INSTALL.md#optional-configuration-updates-from-git).
Pushing to Git doesn't change a running machine.
`nixos-version --configuration-revision` shows the deployed
[platform archive](INSTALL.md#prepare-the-machine) commit.
`nixos-rebuild list-generations` reports it for each generation. Moving to a new
NixOS release is a [manual step](INSTALL.md#channel-setup). Ashell
notifies you when the kernel, modules or initrd change. Reboots are manual.

```sh
sudo nix-channel --list
sudo nix-channel --list-generations
nix --extra-experimental-features nix-command profile diff-closures --profile /nix/var/nix/profiles/system
systemctl list-timers 'nixos-upgrade*.timer'
sudo journalctl -u nixos-upgrade.service -n 30
sudo journalctl -u nixos-upgrade-check.service -n 10
sudo systemctl start nixos-upgrade.service  # run the normal update now
```

Use `sudo nixos-rebuild switch --rollback` or choose an older generation at
boot. Limine lists up to 12 generations. Weekly garbage
collection prunes generations older than 30 days. A generation rollback
doesn't restore `/etc/nixos`, home directories, databases or other mutable files.

## Licence

This configuration is available under the [MIT licence](LICENSE).
See [upstream notices](NOTICE.md) for the templates and desktop references.
