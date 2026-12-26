{ config, lib, pkgs, ... }:
let
  directory = "nixos-upgrade";
  state = "/var/lib/${directory}";
  # Serialise channel writes and activation with an interactive trial.
  lock = ''
    exec 9<"$STATE_DIRECTORY/config.lock"
    ${pkgs.util-linux}/bin/flock -w 360 9
  '';
in
{
  environment.systemPackages = [
    (pkgs.writeShellApplication {
      name = "nixos-update-config";
      runtimeInputs = with pkgs; [
        coreutils diffutils config.programs.git.package gawk gnutar openssh util-linux
        config.nix.package config.systemd.package config.system.build.nixos-rebuild
      ];
      runtimeEnv = {
        UPGRADE_STATE = state;
        DESKTOP_MODULES = lib.boolToString (config ? home-manager);
      };
      text = builtins.readFile ./update-config.sh;
    })
  ];

  system.autoUpgrade = {
    enable = true;
    upgrade = false; # Only refresh the NixOS channel in preStart.
    operation = "switch";
    dates = "04:40";
    persistent = true;
    randomizedDelaySec = "5min";
    allowReboot = false;
  };

  # nixos-rebuild --upgrade can continue after a download fails. Even
  # nix-channel can return success with an expired, cached NixOS release.
  systemd.services.nixos-upgrade = {
    path = [ pkgs.curl ];
    script = lib.mkBefore lock;
    preStart = lock + ''
      # Bound the channel refresh without limiting the rebuild or activation.
      timeout --kill-after=15s 3m nix-channel --update nixos --option tarball-ttl 0
      channel=$(nix-channel --list | sed -n 's/^nixos //p')
      published=$(curl -fsSL --proto '=https' --max-time 60 "$channel/git-revision")
      nixpkgs=$(nix-instantiate --find-file nixpkgs)
      installed=$(<"$nixpkgs/.git-revision")
      if [[ ! $published =~ ^[0-9a-f]{40}$ || $published != "$installed" ]]; then
        echo "The installed NixOS channel does not match the published revision." >&2
        exit 1
      fi
    '';
    postStart = ''
      cd "$STATE_DIRECTORY"
      touch watchdog
      rm -f first-failure failed overdue
    '';
    # ExecStopPost runs on every failed attempt, even during direct retries.
    # A slow failure may never hit the start limit and trigger OnFailure.
    postStop = ''
      cd "$STATE_DIRECTORY"
      if [[ $SERVICE_RESULT != success && ! -e first-failure && ! -e failed ]]; then
        touch first-failure
      fi
    '';
    startLimitIntervalSec = 3600;
    startLimitBurst = 4;
    serviceConfig = {
      StateDirectory = directory;
      Restart = "on-failure";
      RestartMode = "direct";
      RestartSec = "10min";
    };
  };

  # Start the 48-hour grace period once, even if the timer never fires.
  # tmpfiles 'f' preserves the timestamp across boots and unrelated switches.
  systemd.tmpfiles.rules = [
    "f ${state}/watchdog 0644 root root -"
    "f ${state}/config.lock 0600 root root -"
  ];
  # Check independently of the update job, including when it is stuck.
  # Give a missed daily run time to catch up after boot.
  systemd.timers.nixos-upgrade-check.timerConfig.OnBootSec = "15min";
  systemd.services.nixos-upgrade-check = {
    description = "Check for persistent NixOS update failures and overdue updates";
    startAt = "hourly";
    unitConfig.ConditionPathExists = "!${state}/overdue";
    serviceConfig = {
      Type = "oneshot";
      StateDirectory = directory;
    };
    script = ''
      cd "$STATE_DIRECTORY"
      now=$(date +%s)
      last=$(stat -c %Y watchdog)
      if (( now - last >= 48 * 60 * 60 )); then
        echo "No successful NixOS update in 48 hours." >&2
        touch overdue
      elif [[ -e first-failure ]]; then
        first=$(stat -c %Y first-failure)
        if (( now - first >= 60 * 60 )); then
          echo "NixOS update failure unresolved for at least one hour." >&2
          mv first-failure failed
        fi
      fi
    '';
  };

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };
}
