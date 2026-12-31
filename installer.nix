{ lib, pkgs, ... }:
let
  help = ''
    Recovery: rescue    Disks: lsblk -f    Network: nmtui
    UK keyboard. SSH is off. Use sudo -i for administration.
  '';
in
{
  system.stateVersion = "26.11";
  console.keyMap = "uk";
  services.openssh.enable = false;
  environment = {
    systemPackages = [ pkgs.restic pkgs.sbctl pkgs.sbsigntool ];
    etc."RECOVERY.md".source = ./RECOVERY.md;
    shellAliases.rescue = "less /etc/RECOVERY.md";
  };

  image.modules.iso-installer = {
    isoImage.edition = "yz";
    # Use a clean public checkout: the image includes the entire modules directory.
    isoImage.contents = map (source: {
      inherit source;
      target = "/yznixosconfig/${baseNameOf source}";
    }) [
      ./modules ./configuration.nix ./server-configuration.nix ./disk-config.nix ./home.nix ./installer.nix
      ./INSTALL.md ./README.md ./SECURITY.md ./RECOVERY.md ./LICENSE ./NOTICE.md
    ];

    services.getty.helpLine = lib.mkForce (help + ''
      Fresh installation (NixOS manual: nixos-help):
        sudo -i
        cp -R --no-preserve=mode /iso/yznixosconfig .
        cd yznixosconfig
        less +/bootctl INSTALL.md
    '');
  };

  # Netboot puts the whole live system in the initrd. Package it with the
  # kernel and command line so a single machine-local signature covers all three.
  image.modules.recovery = { config, modulesPath, ... }: {
    imports = [ (modulesPath + "/installer/netboot/netboot-minimal.nix") ];
    system.installer.channel.enable = false;
    # The EFI stub triggers this writer, but the live system has no mounted ESP.
    systemd.services.systemd-boot-random-seed.enable = false;
    environment.systemPackages = [ pkgs.rsync ];
    services.getty.helpLine = lib.mkForce help;
    boot.uki.name = "nixos-recovery";
    boot.uki.settings.UKI.Initrd = "${config.system.build.netbootRamdisk}/initrd";
    system.build.image = lib.mkForce config.system.build.uki;
    image.filePath = lib.mkForce config.system.boot.loader.ukiFile;
  };
}
