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
      # Enabling sudo-rs disables sudo and uses a different set of options.
      assertion = config.security.sudo.enable && config.security.sudo.wheelNeedsPassword;
      message = "Keep standard sudo enabled and require wheel members to authenticate.";
    }
    {
      assertion = config.nix.settings.sandbox == true;
      message = "Nix builds require the full sandbox.";
    }
    {
      assertion = !ssh.enable || lib.matchAttrs sshPolicy ssh.settings;
      message = "SSH must reject root, password and keyboard-interactive login.";
    }
    {
      # Stage 1 has its own SSH daemon, root login and host keys on the ESP.
      assertion = !config.boot.initrd.network.ssh.enable;
      message = "Initrd SSH is prohibited. Unlock the disk at the console.";
    }
  ];

  # Hosts opt in to the SSH server and supply their own users and keys.
  services.openssh.settings = sshPolicy;

  boot.kernel.sysctl = {
    "kernel.dmesg_restrict" = 1;
    "kernel.kptr_restrict" = 2;
  };
}
