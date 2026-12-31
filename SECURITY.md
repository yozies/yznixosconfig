# Security boundaries

Use [private reporting](https://github.com/yozies/yznixosconfig/security/advisories/new)
for vulnerabilities. Include the platform commit, NixOS version, profile
and a minimal example with dummy data. Remove identifiers and secrets.

## Policies

The [profiles](modules/profiles) select policy by import. **Required** and
**prohibited** are enforced on the corresponding merged NixOS settings.
Defaults can be changed locally. **Omitted** means the profile leaves a
feature out without forbidding it. See the [profile checks](tests/default.nix).

| Control | Enterprise (EAW) | Specialized (SAW) | Privileged (PAW) | Server (SRV) |
| --- | --- | --- | --- | --- |
| Manual LUKS unlock and signed Limine | Required | Required | Required | Required |
| Default swap | ZRAM only | ZRAM only | ZRAM only | ZRAM only |
| Firewall and full Nix build sandbox | Required | Required | Required | Required |
| Starter account in `wheel` | Yes | Yes | Yes | Yes |
| Standard sudo and `wheel` password | Required | Required | Required | Required |
| Restrict sudo execution to `wheel` | Off by default | Required | Required | Off by default |
| SSH during disk unlock (initrd) | Prohibited | Prohibited | Prohibited | Prohibited |
| SSH server | Off by default | Prohibited | Prohibited | Off by default |
| SSH keys in home directories (starters) | Off by default | No SSH server | No SSH server | Off by default |
| Root, password or keyboard-interactive SSH login | Prohibited | Prohibited | Prohibited | Prohibited |
| Daily upgrades | On by default | On by default | On by default | On by default |
| Automatic reboot | Off by default | Off by default | Off by default | Off by default |
| Shared configuration updates | Manual | Manual | Manual | Manual |
| Home Manager desktop lock | 10 min and before sleep | 10 min and before sleep | 10 min and before sleep | Omitted |
| GVfs and UDisks2 | On by default | On by default | Prohibited | Omitted |
| On-demand disk checks | Baobab and `smartctl` | Baobab and `smartctl` | Baobab and `smartctl` | `smartctl` |
| OpenCode and `c` | Per-account opt-out | Per-account opt-out | Per-account opt-out | Starter operator only |
| Herdr integration | With OpenCode | With OpenCode | With OpenCode | Omitted |

Microsoft's [original PAW guidance](https://learn.microsoft.com/en-us/security/privileged-access-workstations/legacy-privileged-access-devices)
and [security levels](https://learn.microsoft.com/en-us/security/privileged-access-workstations/privileged-access-security-levels)
inspire the workstation roles. These starters retain a local administrator
on dedicated workstations and omit Microsoft's [application and website restrictions](https://learn.microsoft.com/en-us/security/privileged-access-workstations/privileged-access-devices).
Disabling desktop drive mounting leaves USB hardware accessible. Assess
account separation, browsing, credentials and device policy before privileged use.

## Access and trust

The [baseline](modules/security/baseline.nix) restricts kernel logs and
pointers. The starters use root-only Nix trust, signed binary cache paths
and sandboxing. Anyone who can change evaluated modules can run code as
root. Keep `/etc/nixos`, including optional personal profiles, root-owned.
Keep secrets out of Git, the Nix store, boot arguments and the initrd.
The sudo checks cover the standard NixOS sudo options. Review any extra
sudoers, PAM or Polkit rules separately. Accounts outside Home Manager can
still start Niri and lack the shared idle lock.

Installs and [manual updates](INSTALL.md#existing-machines) trust GitHub
and anyone with write access to `main`. Limit writers, use passkeys or
two-factor authentication, protect `main` and review the changes before
rebuilding. Even `nixos-rebuild test` can change data permanently.

## SSH access

All four profiles require console unlock. Only Enterprise and Server allow
incoming SSH after boot. Verify a public key out of
band, save it as `/etc/nixos/operator.pub` and adapt the login:

```nix
services.openssh = {
  enable = true;
  settings.AllowUsers = [ "operator" ];
};
users.users.operator.openssh.authorizedKeys.keyFiles = [ ./operator.pub ];
```

Enabling SSH opens TCP 22 by default. Verify the host fingerprint and
test a second connection. A rollback can restore old authorised keys.

## OpenCode

`c` starts [OpenCode](https://opencode.ai/docs/cli#background-service)
under the local account. It can read project files and send prompts,
files and command output to a hosted provider. Sharing is disabled.
Shell commands, edits and external directory access prompt by default.
Keep privileged credentials and SSH agents separate. Never run OpenCode
with sudo. Review [saved permissions](https://opencode.ai/docs/permissions);
opting out does not delete saved sessions or revoke provider credentials.

On workstations, project settings can override the account defaults.
[Opt out](modules/recipes.md#personal-configuration) on sensitive accounts.
The terminal plugin reports the session ID and status to Herdr's local
socket. Herdr saves the ID to resume the session when restoring a pane.

The [Server starter](server-configuration.nix) adds the package and Bash
alias only to the chosen login. The [settings](modules/opencode-settings.nix)
in `/etc/opencode/opencode.json` apply to all local OpenCode users and take
precedence over project settings.

## Disk and boot protection

[Disko](modules/disk.nix) uses the whole-disk ID and refuses detected
partitions or signatures. Verify the serial yourself. The [storage policy](modules/security/storage.nix)
requires direct manual LUKS mappings for declared filesystems except the
FAT ESP and tmpfs. `/`, `/home`, `/nix` and optional `/swap` share Btrfs.
Only `/swap/swapfile` is supported for disk swap. Raw crypttab options,
key files and empty-passphrase attempts are rejected. Runtime mounts,
key slots, automatic unlock tokens and firmware require separate checks.

The ESP is readable. Firmware verifies [signed Limine](modules/security/secure-boot.nix),
which binds its configuration and the kernel and initrd hashes. Root can
sign new generations with the machine's encrypted `/var/lib/sbctl` keys.
Older signed generations can still boot. Preserve both unlock credentials
and the signing keys. Protect header backups like keys.

Before `boot` and `switch`, NixOS tries configuration enrolment and signing
on a temporary copy of Limine. It checks the installed EFI signature against
the local certificate afterwards. This catches missing or broken keys before
replacement. A failed write can still damage the ESP. These checks cannot
prove that the firmware trusts the certificate or enforces Secure Boot.

## Recovery media

Secure Boot rejects the unsigned installer. The [recovery USB](INSTALL.md#signed-recovery-usb)
uses a single signed EFI image containing its kernel, boot arguments and
live system. Sign only reviewed builds. Both media allow passwordless
console administration. Anyone with a copy of the signed image can boot
it on a machine trusting that key. LUKS still requires a passphrase.
Keep the USB offline and secure, verify it before use and replace stale copies.

[Boot repair](RECOVERY.md#repair-boot) uses `nixos-enter`, which executes
installed code. Avoid it on a suspected compromise. A VM host controls
the guest's firmware and console.

For [Restic](modules/recipes.md#backups), prefer a separate append-only
destination per machine, independent retention and offline recovery
credentials. Keep `/var/lib/restic-client` out of backups.
