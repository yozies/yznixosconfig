{ config, lib, pkgs, ... }:
let
  inherit (config.boot.loader) efi limine;
  directory = if limine.efiInstallAsRemovable then "boot" else "limine";
  loader = "${efi.efiSysMountPoint}/efi/${directory}/BOOTX64.EFI";
  verify = "${pkgs.sbsigntool}/bin/sbverify --cert /var/lib/sbctl/keys/db/db.pem";
in
{
  # Enrol the machine's own keys during installation. Rebuilds use the
  # existing keys on the encrypted root filesystem to sign Limine.
  boot.loader.limine = {
    enable = true;
    secureBoot.enable = true;
    maxGenerations = 12;

    # The 26.11 installer can return success after sbctl sign fails.
    # sbverify exits nonzero for an unsigned image or a different signer.
    extraInstallCommands = ''
      ${verify} ${lib.escapeShellArg loader}
    '';
  };
  environment.systemPackages = [ limine.secureBoot.sbctl pkgs.sbsigntool ];

  # Limine replaces the existing loader before enrolling the config hash
  # and signing. Test both commands on a copy first, using a dummy hash.
  system.preSwitchChecks.signLimine = ''
    case "$2" in
      boot|switch)
        file=$(${pkgs.coreutils}/bin/mktemp /run/limine.XXXXXXXX)
        trap '${pkgs.coreutils}/bin/rm -f "$file"' EXIT
        ${pkgs.coreutils}/bin/cp ${limine.package}/share/limine/BOOTX64.EFI "$file"
        hash=$(${pkgs.coreutils}/bin/b2sum </dev/null)
        ${limine.package}/bin/limine enroll-config "$file" "''${hash%% *}"
        ${lib.getExe limine.secureBoot.sbctl} sign "$file"
        ${verify} "$file"
        ;;
    esac
  '';

  assertions = [
    {
      assertion = limine.enable && limine.secureBoot.enable;
      message = "The platform requires Limine with Secure Boot enabled.";
    }
  ];
}
