{ config, ... }:
{
  # Both dedicated profiles require local administration.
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
