{ lib, pkgs, ... }:
let
  # git archive substitutes the reviewed commit. A plain source copy has
  # no reliable revision, and the target doesn't need a Git checkout.
  revision = "$Format:%H$";
in
{
  imports = [
    ./security/baseline.nix
    ./security/lynis.nix
    ./updates.nix
  ];

  system.configurationRevision =
    lib.mkIf (builtins.match "[0-9a-f]{40}" revision != null) (lib.mkDefault revision);

  # Set your time zone.
  time.timeZone = lib.mkDefault "Europe/London";

  # Select internationalisation properties.
  i18n.defaultLocale = lib.mkDefault "en_GB.UTF-8";
  console.keyMap = lib.mkDefault "uk";

  programs.git = {
    enable = true;
    package = lib.mkDefault pkgs.gitMinimal;
  };

  # Use NixOS's compressed memory defaults. Disk swap is a per-host opt-in.
  zramSwap.enable = lib.mkDefault true;
}
