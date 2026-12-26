{ config, pkgs, ... }:
{
  # Enrol the machine's own keys during installation. Rebuilds use the
  # existing keys on the encrypted root filesystem to sign Limine.
  boot.loader.limine = {
    enable = true;
    secureBoot.enable = true;
    maxGenerations = 12;
  };
  environment.systemPackages = [ pkgs.sbctl ];

  assertions = [
    {
      assertion = config.boot.loader.limine.enable && config.boot.loader.limine.secureBoot.enable;
      message = "The platform requires Limine with Secure Boot enabled.";
    }
  ];
}
