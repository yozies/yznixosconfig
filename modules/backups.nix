let
  credentials = "/var/lib/restic-client";
in
{
  # Import only after provisioning this machine's repository and credentials.
  # Restic reads both files at runtime, outside the Nix store and backup set.
  services.restic.backups.machine = {
    repositoryFile = "${credentials}/repository";
    passwordFile = "${credentials}/password";

    # List additional filesystems and Btrfs subvolumes explicitly on the host.
    paths = [ "/etc/nixos" "/home" ];
    exclude = [ credentials "/home/*/.cache" ];
    extraBackupArgs = [ "--one-file-system" ];
    runCheck = true;
    timerConfig = {
      OnCalendar = "02:00";
      RandomizedDelaySec = "15min";
      Persistent = true;
    };
  };

  # A missed run can start before the backup destination is reachable.
  systemd.services.restic-backups-machine = {
    startLimitIntervalSec = 2 * 60 * 60;
    startLimitBurst = 3;
    serviceConfig = {
      Restart = "on-failure";
      RestartSec = "30min";
    };
  };
}
