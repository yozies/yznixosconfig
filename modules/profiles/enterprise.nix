{ lib, ... }:
{
  imports = [ ../workstation.nix ];
  services.gvfs.enable = lib.mkDefault true;
}
