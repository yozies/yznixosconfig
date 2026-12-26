# Security boundaries

## Reporting a vulnerability

Use [GitHub's private reporting form](https://github.com/yozies/yznixosconfig/security/advisories/new).
Include the platform commit, NixOS version, affected role and a minimal
example with dummy data. Remove keys, credentials, host identifiers and
personal files. Keep sensitive details out of public issues.

## Policies

Hosts select policies with ordinary NixOS imports. Each row adds to the
preceding one. The [role codes](README.md#install) describe the intended
use; changing a hostname does not change policy.

| Policy | Scope | Controls |
| --- | --- | --- |
| [Enterprise](modules/security/baseline.nix) | All machines | Require the firewall, full Nix sandbox and password authentication for wheel sudo. Restrict kernel logs and pointers. Disable root, password and keyboard-interactive SSH login if the host enables SSH. |
| [Specialized](modules/security/specialized.nix) | Dedicated workstations | Only wheel members can execute `sudo`. Reject an enabled SSH server. |
| [Privileged](modules/security/privileged.nix) | Administration workstations | Disable GVfs and reject GVfs or UDisks2 enabled by another module. |

The Privileged policy removes desktop drive integration. It does not
block USB hardware. Before privileged use, verify device policy, recovery
and administrator access on dedicated hardware.

## OpenCode

Every enrolled Enterprise, Specialized and Privileged workstation account
gets the OpenCode CLI. Servers omit it. The platform supplies no provider
credentials and starts no service at login. Running `c` starts or reuses
OpenCode's [per-user background service](https://opencode.ai/docs/cli#background-service).

Check the selected provider before sending a prompt. OpenCode can select a
hosted model even when signed out. Session sharing is disabled by default,
but the provider can receive prompts, file contents and command output.
OpenCode can read ordinary project files without asking.

The [permission prompts](https://opencode.ai/docs/permissions) let you review
shell commands, edits and access to external directories. Project and agent
settings can change these defaults, and **Allow always** saves approvals.
Approved commands run with the account's access, including its network
connections and SSH agent.

On a SAW or PAW, keep administrative credentials out of the account used
for OpenCode. Prefer a separate non-wheel login with only the files needed
for the task. Never run OpenCode under `sudo` or supply keys, passphrases
or recovery material. [Opt out](modules/recipes.md#opencode) on accounts
that handle privileged access.

## Checking a running machine

The workstation's **Super+D → Security** menu reads the running system.
`sbctl status` reports firmware state. `lsblk` follows the device behind
`/` to its LUKS container. The firewall row reports the service state,
not a test of individual rules. **Scheduled** means the update timer is
active; failed and overdue updates take precedence. Incoming SSH depends
on the host policy. A TPM is optional.

**Service isolation** runs `systemd-analyze security`. Lower exposure
scores indicate tighter systemd sandboxing. A service that needs broad
system access can score highly by design. These scores don't measure
software vulnerabilities or give the machine an overall security grade.

Both roles include [Lynis](modules/recipes.md#full-security-audit). An audit
runs as root only on request for checks such as LUKS detection. Its
[profile](modules/security/lynis.nix)
selects the machine role, disables report uploads and leaves Lynis updates
to NixOS. The menu only checks for a report until an administrator requests
the findings. Treat them as suggestions: some tests assume conventional
Linux paths or package managers. Apply relevant changes through NixOS.

## Disk and boot protection

The Enterprise baseline requires [signed Limine](modules/security/secure-boot.nix)
and [encrypted storage](modules/security/storage.nix) on every machine.
`/`, `/home`, `/nix` and optional `/swap` share one Btrfs filesystem on a
manually unlocked LUKS2 container. Directories and subvolumes are both supported.

The checks use each enabled `fileSystems` entry's effective `mountPoint`,
including nested mounts such as `/home/operator` and `/var/lib/sbctl/keys`.
Only the FAT EFI System Partition and memory-backed `tmpfs` are exempt
from the direct `/dev/mapper/<name>` requirement. Additional data disks
need their own LUKS mappings. The standard layout excludes intervening
LVM, bind and network mounts in `fileSystems`.

Use the typed NixOS LUKS options for these mappings. The checks reject
`keyFile`, `tryEmptyPassphrase` and raw `crypttabExtraOpts`, which can
enable automatic unlock.

ZRAM stays in memory. The only supported `swapDevices` entry is the
[optional swap file](INSTALL.md#optional-disk-swap) at `/swap/swapfile`
on the encrypted root filesystem. Check the actual backing device before
enabling it. These checks cover the NixOS declarations, not arbitrary
mounts or swap activated at runtime.

At installation, verify LUKS2, a manual unlock prompt, an independent
recovery passphrase and firmware signature enforcement. Nix evaluation
cannot inspect the disk's key slots or the machine's firmware.

Use `cryptsetup luksDump` to [verify the target](INSTALL.md#verify-the-target)
has two passphrase slots and no automatic unlock tokens. Test both
passphrases separately. Keep the recovery passphrase offline and protect
any LUKS header backup like a key. Enrol the signing keys in firmware
before first boot.

The [Disko layout](modules/disk.nix) targets partitions by whole-disk ID,
so a second disk with the same labels cannot redirect the mounts. Formatting
refuses detected signatures or partitions. Still check the drive's serial:
an empty signature scan cannot prove a disk contains no valuable data.

The EFI System Partition is readable without unlocking
the disk. Keep secrets out of boot parameters and the initrd. Firmware
checks the signature on Limine. The signed loader binds its configuration
by hash, and that configuration contains the kernel and initrd hashes.

The signing keys live under `/var/lib/sbctl` on encrypted storage. Root
can sign new generations, so this protects against offline boot changes,
not a compromised running administrator. Older signed generations can
still boot. The VM host controls both the firmware and the console.

## Recovery media

The custom installer contains a readable copy of the platform archive.
Protect the ISO and its build outputs. Anyone with access to the build
machine's Nix store can read the inputs. The installer disables SSH and
allows passwordless sudo at the console. A live administrator can overwrite
disks and access unlocked data. LUKS still requires a passphrase.

Secure Boot rejects the unsigned installer. Before relying on another
distribution, test that it boots with the machine's existing trust settings
and has the tools for the intended repair. General disk utilities can copy
files; the [NixOS boot repair](RECOVERY.md#repair-boot) also needs `nixos-enter`.
Keep Secure Boot enabled and the existing firmware keys intact.

Verify the medium against a trusted source before entering any secret.
Keep the console, including remote management, under your control.
`nixos-enter` runs code from the installed system: avoid it if compromise
is suspected.

## Accounts and configuration

Both [installation starters](INSTALL.md) create one local administrator
and leave SSH disabled. Supply authorised keys on the destination machine.
Keep passwords, private keys and other secrets out of Nix expressions,
the Nix store and Git history. Other users can read store contents, including
identity details embedded in generated configuration files.

Review changes before putting them in root-owned `/etc/nixos`. This includes
optional Home Manager profiles: the unattended rebuild evaluates that code
as root. Avoid imports from user-writable checkouts.

The public platform needs no credentials for [on-demand configuration updates](modules/recipes.md#configuration-updates).
For a private profile, use a root-owned read-only credential scoped to that
repository. Verify the SSH host key before first use. Keep tokens out of
remote URLs. Only the interactive command contacts these remotes.

### Signed configuration releases

Each machine [enrols its own sources](modules/recipes.md#configuration-updates).
Authenticate the public key fingerprint and current tag object ID over a
trusted channel independent of the repository. A key supplied only by the
download site would let a compromised site choose its own signer. Keep
`/var/lib/nixos-config` root-owned (0700), with root-owned
`platform.allowed_signers` and optional `personal.allowed_signers` files
(0600). Use different release keys for unrelated repositories. Anyone with
an authorised key for either source can publish code that runs as root.

`nixos-update-config` selects the highest numeric `vMAJOR.MINOR.PATCH` tag
without leading zeroes. Git and OpenSSH verify its signature, signed version
and direct commit target. The updater exports that exact commit. A missing,
invalid or untrusted release stops the update. There is no fallback to an
earlier tag or branch. Individual development commits can be unsigned.

The first verified tag establishes a minimum version for that source. The
updater accepts the identical tag again, or a higher version whose commit
contains the accepted history. It rejects replacements of the same version,
rewinds and divergent history. After a successful switch it records all
sources together in a Git transaction under `refs/nixos/accepted/`. Keep
these references across key changes and manual system rollbacks. After a
backup restore, confirm the recorded versions are current before updating.
A server can still withhold releases or prevent updates altogether.

For planned rotation, independently confirm the replacement fingerprint,
add the new public key on another line in the source's signer file, then
remove the old entry once the new release is accepted. For suspected
compromise, stop Git updates, revoke the affected key locally and inspect
the system and history before resuming. Removing a key on GitHub has no
effect on machine-local trust.

A tag authenticates a source snapshot. The installer image, channels, other
dependencies and local edits have their own trust requirements. Review
the diff and the origin of desktop channel updates **before** approving the
build and test. This first approval executes code as root. Rejecting a trial
cannot undo data disclosure or every change to mutable files.

### SSH key ownership

Incoming SSH is an explicit host decision on Enterprise workstations and
servers. Both starters disable home-directory key files. For example, after
verifying the connecting device's public key fingerprint through a trusted
channel, save that public key as `/etc/nixos/operator.pub` and add:

```nix
services.openssh = {
  enable = true;
  settings.AllowUsers = [ "operator" ];
};
users.users.operator.openssh.authorizedKeys.keyFiles = [ ./operator.pub ];
```

Substitute the actual account. Enabling SSH opens TCP port 22 by default.
Check the host fingerprint at the console. Test another connection before
closing the first one. Remove revoked keys locally and rebuild; a rollback
can restore old keys. Specialized and Privileged workstations prohibit SSH
servers.

## Backup access

For [optional backups](INSTALL.md#optional-backups), give each machine access
only to its own repository. Enforce append-only access at the destination
where supported. Manage retention with separate administrative credentials:
encryption alone does not prevent a client from deleting snapshots.

Use `restic key add` from a trusted maintenance system to add an independent
recovery password. Keep it and the information needed to reach the repository
offline, separate from the client. The backup excludes `/var/lib/restic-client`
even if you add `/var/lib` to the backup set. Keep recovery material out of
the backup set, Git and the Nix store.

## Virtual machines

The host controls virtual storage, firmware, consoles and guest agents.
Use separate test credentials and a [disposable disk and firmware](tests/README.md).
Avoid shared folders, clipboard integration and forwarded ports when testing
dedicated workstation policies.
