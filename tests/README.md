# Testing yznixosconfig

Start with the [local checks](../README.md#local-checks). The test commands
use a generic x86-64 QEMU hardware profile, a test disk ID and a temporary
SSH key. The private key is discarded before evaluation. Never install a
test result. Generate the hardware configuration on the installation target.

## Remote checks

Use a trusted NixOS 26.11 test machine with the [channels for that role](../INSTALL.md#channel-setup),
Git and `ssh-keygen`. Configure your own SSH aliases and verify each host
key at its console. As an ordinary user, from a Git checkout:

```sh
./tests/check.sh server --via-ssh test-server
./tests/check.sh workstation --via-ssh test-workstation
```

Replace the aliases with your own. The command sends working copies of
tracked inputs, including local edits, to a temporary directory on the
target. Add new source files to Git's index before testing. Remove private
data from test inputs. The remote command needs no sudo or Git credentials.

## Signed releases

You can develop on any Git branch while the installed configuration stays
on stable releases. Neither check requires publishing a commit or changing
NixOS channels. Run only reviewed code on a trusted test host. For a live
trial of a development commit use a disposable VM and the
[manual installation path](../INSTALL.md#prepare-the-machine). Keep the
host's `/etc/nixos` independent of the working checkout.

Both suites run [the release tests](config-releases.sh) in a Nix sandbox.
Temporary SSH keys, a signing agent and two local Git repositories exercise
enrolment, numeric version ordering, unsigned development commits, invalid
or relabelled tags, separate signer lists, rewinds and divergent history.
The tests simulate NixOS commands to check review, activation failures and
rollback of the sources, channels and accepted versions. No signing secret
is required from the operator.

## Disposable VM

For an installation test, use a fresh Q35 UEFI VM with a new OVMF variable
store, four virtual CPUs, 8 GiB RAM and a blank 60 GiB VirtIO disk with
a unique serial. Keep physical drives and existing VM disks detached.
Use a Secure Boot-capable firmware in Setup Mode. For the Niri desktop,
use VirtIO graphics with 3D acceleration and a working render node.

Boot a verified installer and follow the [installation guide](../INSTALL.md).
Use only test credentials. Match the serial and whole disk ID before
partitioning. Generate the hardware scan inside the VM. Allow outbound
network access for installation and updates. Use the console for disk
unlock, firmware enrolment and the first login. Verify that any keys
enrolled in the guest belong to that guest or are otherwise explicitly
trusted. Keep the hypervisor's firmware settings separate.

## Boot checks and recovery

After enabling Secure Boot in the guest and starting the installed system:

```sh
sudo sbctl status
sudo sbctl verify /boot/efi/limine/BOOTX64.EFI
lsblk -f
findmnt -T /home
swapon --show
systemctl --failed
systemctl list-timers 'nixos-upgrade*'
```

Require Setup Mode disabled, Secure Boot enabled, a signed loader and
`cryptroot` backing `/`, `/home` and `/nix`. Check each passphrase separately.
Choose the unsigned installer once in the guest's firmware menu. Require
rejection and confirm that the signed installation still boots.

Run `sudo systemctl start nixos-upgrade.service`, review the journal and
signature, then reboot manually. Test an older generation in Limine.
For dedicated workstations, also check for no SSH listener and wheel-only
sudo execution. UDisks2 should be absent on the Privileged workstation.

For offline recovery, use disposable copies of the powered-off VM disk and
firmware. Test trusted live media with Secure Boot enabled. Disconnect the
network and check for automatic mounts and swap. Exercise
[read-only file rescue](../RECOVERY.md#copy-files) to another encrypted
virtual disk. Verify the copy and a disposable Restic restore. The
[boot repair procedure](../RECOVERY.md#repair-boot) requires `nixos-enter`.
Check that the original signing key, login and sample files survive repair.
