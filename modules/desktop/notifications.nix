{ pkgs, ... }:
let
  state = "/var/lib/nixos-upgrade";
  problems = [ "${state}/failed" "${state}/overdue" ];
  waitForNotifications = "${pkgs.glib.bin}/bin/gdbus wait --session --timeout 30 org.freedesktop.Notifications";
in
{
  # Watch for new problems and check for a missed one at desktop login.
  # PathChanged avoids repeating the alert while a marker exists.
  systemd.user.paths.upgrade-notice = {
    Unit = {
      Description = "Watch for failed or overdue NixOS updates";
      PartOf = [ "graphical-session.target" ];
    };
    Install.WantedBy = [ "graphical-session.target" ];
    Path.PathChanged = problems;
  };

  systemd.user.services.upgrade-notice = {
    Unit = {
      Description = "Report failed or overdue NixOS updates";
      ConditionPathExists = map (path: "|${path}") problems;
      After = [ "graphical-session.target" ];
    };
    Install.WantedBy = [ "graphical-session.target" ];
    Service = {
      Type = "oneshot";
      ExecCondition = waitForNotifications;
      ExecStart = pkgs.writeShellScript "upgrade-notice" ''
        if [[ -e ${state}/overdue ]]; then
          title="No successful update in 48 hours"
        elif [[ -e ${state}/failed ]]; then
          title="System update failed"
        else
          exit 0
        fi
        exec ${pkgs.libnotify}/bin/notify-send -a NixOS -u critical \
          "$title" "Open System Updates to view the log."
      '';
    };
  };

  # Start at desktop login. NixOS restarts nixos-activation.service on each
  # switch, so keep the check active to share that restart via PartOf.
  systemd.user.services.reboot-notice = {
    Unit = {
      Description = "Notify when the active NixOS boot files have changed";
      PartOf = [ "graphical-session.target" "nixos-activation.service" ];
      After = [ "graphical-session.target" "nixos-activation.service" ];
    };
    Install.WantedBy = [ "graphical-session.target" ];
    Service = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = pkgs.writeShellScript "reboot-notice" ''
        set -eu
        # Compare the same boot files as system.autoUpgrade.allowReboot.
        readlink=${pkgs.coreutils}/bin/readlink
        booted=$($readlink /run/booted-system/{initrd,kernel,kernel-modules})
        current=$($readlink /run/current-system/{initrd,kernel,kernel-modules})
        stamp="$XDG_RUNTIME_DIR/nixos-reboot-notice"
        if [[ "$booted" == "$current" ]]; then
          ${pkgs.coreutils}/bin/rm -f "$stamp"
        elif [[ ! -f "$stamp" || "$(<"$stamp")" != "$current" ]]; then
          ${waitForNotifications} || exit 0
          ${pkgs.libnotify}/bin/notify-send -a NixOS "Restart recommended" \
            "Reboot when convenient to use the updated kernel or boot files."
          echo "$current" > "$stamp"
        fi
      '';
    };
  };
}
