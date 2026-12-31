{ config, ... }:
{
  imports = [ ../workstation.nix ../security/dedicated.nix ];

  # Another desktop package can also enable UDisks2 independently of GVfs.
  assertions = [
    {
      assertion = !config.services.gvfs.enable && !config.services.udisks2.enable;
      message = "Privileged workstations must not enable GVfs or UDisks2.";
    }
  ];
}
