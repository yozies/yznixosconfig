{ config, lib, ... }:
let
  ssh = config.services.openssh;
  sshPolicy = {
    PermitRootLogin = "no";
    PasswordAuthentication = false;
    KbdInteractiveAuthentication = false;
  };
in
{
  imports = [
    ./secure-boot.nix
    ./storage.nix
  ];

  # Check the final values after all imports, including forced overrides.
  assertions = [
    {
      assertion = config.networking.firewall.enable;
      message = "The firewall must be enabled.";
    }
    {
      assertion = config.security.sudo.wheelNeedsPassword;
      message = "Wheel members must authenticate for sudo.";
    }
    {
      assertion = config.nix.settings.sandbox == true;
      message = "Nix builds require the full sandbox.";
    }
    {
      assertion = !ssh.enable || lib.matchAttrs sshPolicy ssh.settings;
      message = "SSH must reject root, password and keyboard-interactive login.";
    }
  ];

  # Hosts opt in to the SSH server and supply their own users and keys.
  services.openssh.settings = sshPolicy;

  boot.kernel.sysctl = {
    "kernel.dmesg_restrict" = 1;
    "kernel.kptr_restrict" = 2;
  };
}
