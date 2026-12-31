# Server starter for /etc/nixos/configuration.nix. Keep console access for disk unlock.
let
  user = "operator";
in
{
  imports = [
    ./hardware-configuration.nix
    ./disk-config.nix
    ./modules/profiles/server.nix
    (import ./modules/server-opencode.nix user) # Remove after troubleshooting.
  ];

  networking.hostName = "server";
  boot.loader.efi.canTouchEfiVariables = true;

  # Set the password with passwd. Remote access is a separate host decision.
  users.users.${user} = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
  };

  # If this host enables SSH, accept only keys declared by the administrator.
  services.openssh.authorizedKeysInHomedir = false;

  # Keep the initial value when upgrading channels.
  system.stateVersion = "26.11";
}
