{ lib, pkgs, ... }:
{
  image.modules.iso-installer = {
    isoImage.edition = "yz";
    isoImage.contents = [ { source = ./platform.tar; target = "/platform.tar"; } ];

    console.keyMap = "uk";
    services.openssh.enable = false;
    environment = {
      systemPackages = [ pkgs.restic pkgs.sbctl ];
      etc."RECOVERY.md".source = ./RECOVERY.md;
      shellAliases.rescue = "less /etc/RECOVERY.md";
    };
    services.getty.helpLine = lib.mkForce ''
      Recovery: rescue    Disks: lsblk -f    Network: nmtui
      UK keyboard. SSH is off. Use sudo -i for administration.
      Fresh installation (NixOS manual: nixos-help):
        sudo -i
        sha256sum /iso/platform.tar  # Check against the source before extracting
        tar --no-same-owner --one-top-level=platform -xf /iso/platform.tar
        cd platform
        less +/bootctl INSTALL.md
    '';
  };
}
