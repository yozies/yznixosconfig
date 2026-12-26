disk:
let
  disko = builtins.fetchTarball {
    url = "https://github.com/nix-community/disko/archive/v1.13.0.tar.gz";
    sha256 = "sha256-CNzzBsRhq7gg4BMBuTDObiWDH/rFYHEuDRVOwCcwXw4=";
  };
  subvolume = mountpoint: {
    inherit mountpoint;
    mountOptions = [ "compress=zstd:3" "noatime" ];
  };
in
if builtins.match "/dev/disk/by-id/[a-zA-Z0-9._:+-]+" disk == null
  || builtins.match ".*-part[0-9]+" disk != null
then throw "Choose a whole disk in /dev/disk/by-id/ in disk-config.nix"
else
{
  imports = [ "${disko}/module.nix" ];
  # Keep the module available for offline evaluation after garbage collection.
  system.extraDependencies = [ disko ];

  disko.devices.disk.system = {
    device = disk;
    destroy = false;
    # Even without destroy, format can rewrite an existing partition table.
    preCreateHook = ''
      unset IN_DISKO_TEST # Never use Disko's test passphrase.
      signatures=$(wipefs --no-act "$device")
      if [[ $(lsblk -nro TYPE,RO "$device") != "disk 0" || -n $signatures || -e /dev/mapper/cryptroot ]]; then
        echo "Expected a blank, writable disk ($device) and an unused cryptroot." >&2
        exit 1
      fi
    '';
    content = {
      type = "gpt";
      # Partition labels can be identical on two attached system disks.
      partitions.ESP = {
        device = "${disk}-part1";
        label = "ESP";
        size = "1G";
        type = "EF00";
        content = {
          type = "filesystem";
          format = "vfat";
          extraArgs = [ "-F" "32" "-n" "ESP" ];
          mountpoint = "/boot";
          mountOptions = [ "umask=0077" ];
        };
      };
      partitions.LUKS = {
        device = "${disk}-part2";
        label = "LUKS";
        size = "100%";
        type = "8309";
        content = {
          type = "luks";
          name = "cryptroot";
          extraFormatArgs = [ "--type" "luks2" ];
          content = {
            type = "btrfs";
            extraArgs = [ "-L" "nixos" ];
            subvolumes."@" = subvolume "/";
            subvolumes."@home" = subvolume "/home";
            subvolumes."@nix" = subvolume "/nix";
          };
        };
      };
    };
  };
}
