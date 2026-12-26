{ config, ... }:
{
  # Only administrators need to run sudo on dedicated workstations.
  security.sudo.execWheelOnly = true;

  assertions = [
    {
      assertion = config.security.sudo.execWheelOnly;
      message = "Dedicated workstations must restrict sudo execution to wheel.";
    }
    {
      assertion = !config.services.openssh.enable;
      message = "Dedicated workstations must not run an SSH server.";
    }
  ];
}
