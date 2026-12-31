{ lib, ... }:
let
  # Home Manager release-26.11. Refresh with a reviewed configuration change.
  homeManager = builtins.fetchTarball {
    url = "https://github.com/nix-community/home-manager/archive/c122f642a321c80f75ddc9d0748c347c5c77b03c.tar.gz";
    sha256 = "sha256-j0uGuRRORJIchOcBw1/06AR+0T2idoqSL1+RKg534Ok=";
  };
in
{
  imports = [ ./common.nix ./desktop "${homeManager}/nixos" ];
  # Keep the source through garbage collection for unattended rebuilds.
  system.extraDependencies = [ homeManager ];
  environment.etc."lynis/custom.prf".text = "machine-role=workstation\n";

  # Configure network connections interactively with nmcli or nmtui.
  networking.networkmanager.enable = lib.mkDefault true;

  # Hosts choose which accounts to manage.
  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    sharedModules = [ ./desktop/home.nix ];
  };
}
