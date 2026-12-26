{ lib, ... }:
{
  imports = [
    ./common.nix
    ./desktop
    <home-manager/nixos>
  ];

  # Configure network connections interactively with nmcli or nmtui.
  networking.networkmanager.enable = lib.mkDefault true;

  # Hosts choose which accounts to manage.
  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    sharedModules = [ ./desktop/home.nix ./desktop/notifications.nix ];
  };

  # Keep the active generation's module sources in its upgrade service.
  # Manual rebuilds read the channels; nixpkgs stays current on every rebuild.
  system.autoUpgrade.flags = [
    "-I" "home-manager=${builtins.storePath <home-manager>}"
    "-I" "stylix=${builtins.storePath <stylix>}"
  ];
}
