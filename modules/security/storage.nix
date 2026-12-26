{ config, lib, ... }:
let
  # Check the actual mount targets used in fstab, not the Nix attribute names.
  mounts = builtins.attrValues config.fileSystems;
  root = lib.findFirst (fs: fs.mountPoint == "/") null mounts;
  systemMounts = lib.filter (fs: builtins.elem fs.mountPoint [ "/" "/home" "/nix" "/swap" ]) mounts;
  isEsp = fs: fs.mountPoint == config.boot.loader.efi.efiSysMountPoint && fs.fsType == "vfat";

  # Direct LUKS mounts use /dev/mapper/<name>.
  # Raw crypttab options can request automatic unlock, e.g. tpm2-device.
  manualDevices = lib.filterAttrs (
    _: device: device.keyFile == null && !device.tryEmptyPassphrase && device.crypttabExtraOpts == [ ]
  ) config.boot.initrd.luks.devices;
  mappers = map (name: "/dev/mapper/${name}") (builtins.attrNames manualDevices);
in
{
  assertions = [
    {
      assertion = root != null && lib.all (
        fs: fs.fsType == "btrfs" && fs.device == root.device
      ) systemMounts;
      message = "/, /home, /nix and optional /swap must share the root Btrfs filesystem.";
    }
    {
      assertion = lib.all (swap: swap.device == "/swap/swapfile") config.swapDevices;
      message = "Disk swap must use /swap/swapfile on the encrypted Btrfs filesystem.";
    }
    {
      assertion = lib.all (device: !(device ? writeback-device)) (
        builtins.attrValues config.services.zram-generator.settings
      );
      message = "ZRAM must stay in memory; disk writeback is not supported.";
    }
  ] ++ map (fs: {
    assertion = isEsp fs || fs.fsType == "tmpfs" || builtins.elem fs.device mappers;
    message = "${fs.mountPoint} must use a declared /dev/mapper LUKS device with manual unlock (no keyFile, tryEmptyPassphrase or crypttabExtraOpts).";
  }) mounts;
}
