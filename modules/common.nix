{ lib, pkgs, ... }:
{
  imports = [ ./security/baseline.nix ];

  # Set your time zone.
  time.timeZone = lib.mkDefault "Europe/London";

  # Select internationalisation properties.
  i18n.defaultLocale = lib.mkDefault "en_GB.UTF-8";
  console.keyMap = lib.mkDefault "uk";

  programs.git = {
    enable = true;
    package = lib.mkDefault pkgs.gitMinimal;
  };

  environment.systemPackages = [ pkgs.lynis pkgs.smartmontools ];
  environment.etc."lynis/custom.prf".text = ''
    skip-upgrade-test=yes
    upload=no
  '';

  # Follow root's stable NixOS channel. Reboot at the console for LUKS unlock.
  system.autoUpgrade = {
    enable = true;
    dates = "04:40";
    randomizedDelaySec = "5min";
    allowReboot = false;
  };
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };

  # Use NixOS's compressed memory defaults. Disk swap is a per-host opt-in.
  zramSwap.enable = lib.mkDefault true;
}
