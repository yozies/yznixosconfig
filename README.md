# yznixosconfig

NixOS 26.11 for x86-64 UEFI machines. Each machine owns its hardware scan,
disk ID, accounts and one [profile](modules/profiles). All profiles use
manual LUKS2 unlock, Btrfs, signed Limine and daily NixOS upgrades.

| | Enterprise | Specialized | Privileged | Server |
| --- | --- | --- | --- | --- |
| Profile | [enterprise.nix](modules/profiles/enterprise.nix) | [specialized.nix](modules/profiles/specialized.nix) | [privileged.nix](modules/profiles/privileged.nix) | [server.nix](modules/profiles/server.nix) |
| Desktop | Niri | Niri | Niri | None |
| Incoming SSH | Opt-in | Prohibited | Prohibited | Opt-in |
| Wheel-only sudo | Optional | Required | Required | Optional |
| Desktop drives | Enabled | Enabled | Prohibited | Omitted |
| OpenCode and `c` | Opt-out | Opt-out | Opt-out | Starter operator only |
| Herdr integration | With OpenCode | With OpenCode | With OpenCode | Omitted |

**[Install](INSTALL.md)** · **[Security policies](SECURITY.md#policies)** ·
**[Change an existing installation](INSTALL.md#existing-machines)** · **[Recover](RECOVERY.md)**

## Configuration

Start with [configuration.nix](configuration.nix) or [server-configuration.nix](server-configuration.nix).
The workstation profiles import [workstation.nix](modules/workstation.nix),
which adds the [desktop](modules/desktop) and integrated Home Manager to
[common.nix](modules/common.nix). Server imports Common directly.

Type `c` in an interactive Bash shell to start [OpenCode](SECURITY.md#opencode).
The Server starter includes it temporarily for troubleshooting. Remove the
`server-opencode.nix` import to leave it out.

Keep local changes in `/etc/nixos/configuration.nix` and files it imports.
You can then [update the shared modules](INSTALL.md#existing-machines) separately. See the
[recipes](modules/recipes.md) for accounts, packages, personal settings and disks.
A single system rebuild applies both NixOS and Home Manager changes.

### Test a change

Work at the console and keep a copy of the original files. The daily job
reads `/etc/nixos`, including changes you haven't tested. Pause it while editing
and wait for any active upgrade to finish:

```sh
sudo systemctl stop nixos-upgrade.timer
systemctl status nixos-upgrade.service
```

Try a change without changing the boot default:

```sh
sudoedit /etc/nixos/configuration.nix
sudo nixos-rebuild test
```

A rebuild can restart the upgrade timer. Pause it again while testing.
Check login, desktop and services. If using SSH, test a second connection.
To keep the change, run `sudo nixos-rebuild switch`. To undo it, restore
the original files and reboot. Either way, check the saved files and resume:

```sh
sudo systemctl start nixos-upgrade.timer
```

## Updates and recovery

`system.autoUpgrade` runs at 04:40 local time plus up to five minutes,
catches up after a missed run and leaves reboots to you. It updates NixOS
and applications from root's `nixos` channel using the local configuration.
It never pulls this repository. Disko and Home Manager are pinned in the
modules and retained in the Nix store.

```sh
sudo systemctl start nixos-upgrade.service  # run now
systemctl list-timers nixos-upgrade.timer
sudo journalctl -u nixos-upgrade.service -I  # last run, including downloads
sudo journalctl -eu nixos-upgrade.service
nixos-version
sudo nixos-rebuild list-generations
```

On workstations, **Super+U → Update schedule** shows when the timer fires
next. **Last update status** and **Update log** need system journal access.
If a channel download says `using cached version`, the refresh failed even
if the rebuild succeeded.

With [separate logins](modules/recipes.md#separate-workstation-logins),
use the administrator console for manual upgrades and system logs.
Daily upgrades run independently of who is signed in.

A successful run can leave the system unchanged. **Package changes** (`nvd history`)
compares packages once you have two generations. **Package dependencies**
(`nix-tree`) explores the running system. Press **Super+F** for a wider view.

There are no custom alerts or retries. If a rebuild reports a signing or
verification error, **stay booted**. Check `/boot`, free space and the
original `/var/lib/sbctl` keys. Correct the fault, rebuild and [verify the
loader](INSTALL.md#enrol-and-boot) before restarting.

Reboot when convenient after kernel or boot changes. For a bad switch,
select an older generation in Limine or
run `sudo nixos-rebuild switch --rollback`. Restore the source separately.
Limine lists up to 12 generations; weekly garbage collection prunes generations
older than 30 days. Prepare and test a [signed recovery USB](INSTALL.md#signed-recovery-usb)
while the machine works. See [offline recovery](RECOVERY.md) if nothing boots.

## Desktop

Niri, Ashell and Walker use [Tokyo Night](modules/desktop/tokyo-night.nix).
Foot supplies its bundled Tokyo Night colours to tmux, Herdr and Bat. GTK 3 uses
Tokyonight-Dark; GTK 4 uses its dark preference and Qt uses its GTK 3 plugin.
Press **Super+K** for Niri's [bindings](modules/desktop/config.kdl).

| Shortcut | Action |
| --- | --- |
| Super+D / Super+Alt+Space | Search apps and actions / apps only |
| Super+Enter / Super+Alt+Enter / Super+Ctrl+Enter | Foot / tmux / Herdr |
| Super+Alt+K / Super+Ctrl+K | Search tmux / Herdr shortcuts |
| Super+E | Open Files |
| Ctrl+Shift+N / Super+Alt+Shift+F in Foot | New terminal / Files in the shell's directory |
| Super+B / Super+Shift+Alt+B | Firefox / private window |
| Super+Shift+N / Super+Shift+T | Text editor / system monitor |
| Super+U / Super+Esc | System updates / session controls |
| Super+Ctrl+L / Super+Shift+E | Lock / confirm logout |
| Super+Space / Super+Shift+Space | Overview / toggle bar |
| Super+Q / Super+F / Super+T | Close / fullscreen / float |
| Super+Arrows / Super+Shift+Arrows | Focus / move windows |
| Super+1…0 / add Shift | Focus a workspace / move a window there |
| Print / Ctrl+Print / Alt+Print | Region / screen / window |
| Super+Ctrl+Print / Super+Print / Super+Ctrl+E | Copy text with OCR / colour / emoji |

**Super+D** opens the [desktop menu](modules/desktop/menus.nix). Type to search
all apps and actions. Under **Tools**, open **System resources** to monitor
processes, **System services** (`isd`) to inspect services and timers, or
**System logs** (KJournald Browser) to filter by service, boot and priority.
**Disk usage** (Baobab) finds large folders. **Disk health** reads the system
drive's SMART status and attributes with `sudo smartctl -H -A`. On VirtIO
or without a configured Disko system disk, it shows Btrfs error counts instead.

**Setup** opens network, audio and display controls and local recipes.
The network action appears when NetworkManager is enabled.
**Security** opens individual system tools. For accounts enrolled in Home
Manager, Swayidle locks after ten minutes and before sleep. Logging out
leaves SSH sessions open.

**Super+Enter** opens Foot in your home directory. Foot's own shortcuts use
the last directory reported by the local shell. Inside tmux or Herdr, use
`open .` for the active pane's folder.

In Foot use `t` for the Work tmux session or `h` for Herdr.
Press **Ctrl+Space**, release, then:

| Key | [tmux](modules/desktop/tmux.conf) and [Herdr](modules/desktop/herdr.toml) |
| --- | --- |
| `?` / `q` / `d` | Help / reload / detach |
| `h` / `v` / `z` / `x` | Split below / right / zoom / close pane |
| `c` / `r` / `k` | New / rename / close window or tab |
| `j` / Alt+D | Pick a folder / open a development layout |
| `u` | Run the NixOS upgrade service |

Run `tdl` or `hdl` to split the current pane into editor, tool and shell.
Try `tdl c` or `hdl btm c`. `ff` previews files, Ctrl+R searches history
and `z name` jumps to a frequent directory.

Run `c` in a Herdr pane to start full-screen OpenCode. Home Manager links
[Herdr's plugin](https://herdr.dev/tui/docs/integrations/#opencode) so Herdr
can show when OpenCode needs input and reopen the session after Herdr restarts.
Check `herdr agent list` in another pane for `herdr:opencode` once a session
is open. `herdr integration status` checks for a manual installation and
can say `not installed`. There's no need to install a second copy.

## Check all four profiles

On NixOS, from this directory as an ordinary user:

```sh
nix-build tests --no-out-link
```

The [check](tests/default.nix) evaluates the installation starters with
disposable hardware and disk settings. It tests policy differences, rejected
overrides, separate logins and per-user opt-out. It never activates a system
or formats a disk.
For boot changes use a disposable UEFI VM with separate firmware and a blank
virtual disk. Check both passphrases, signed boot, rejection of unsigned media,
an older generation and [recovery](RECOVERY.md). Check the desktop interactively.

[MIT licence](LICENSE) · [Upstream notices](NOTICE.md)
