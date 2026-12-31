# Workstation starter for /etc/nixos/configuration.nix.
# Choose the local login and hostname before installing. Set the password with passwd.
{ config, lib, ... }:
let
  user = "operator";
in
{
  imports = [
    ./hardware-configuration.nix
    ./disk-config.nix
    ./modules/profiles/enterprise.nix
  ];

  networking.hostName = "workstation";
  boot.loader.efi.canTouchEfiVariables = true;

  users.users.${user} = {
    isNormalUser = true;
    extraGroups = [ "wheel" ] ++ lib.optional config.networking.networkmanager.enable "networkmanager";
  };

  # Enrol this account in the shared desktop. No personal profile is required.
  home-manager.users.${user}.home.stateVersion = "26.11";

  # If this host enables SSH, accept only keys declared by the administrator.
  services.openssh.authorizedKeysInHomedir = false;

  # Keep both state versions at their initial values when upgrading NixOS.
  system.stateVersion = "26.11";
}
