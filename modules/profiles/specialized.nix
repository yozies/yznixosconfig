{ lib, ... }:
{
  imports = [ ../workstation.nix ../security/dedicated.nix ];
  services.gvfs.enable = lib.mkDefault true;
}
