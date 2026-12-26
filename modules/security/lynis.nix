{ config, pkgs, ... }:
{
  environment.systemPackages = [
    pkgs.lynis
    (pkgs.writeShellApplication {
      name = "lynis-findings";
      text = ''
        report=/var/log/lynis-report.dat
        if [[ ! -f $report ]]; then
          echo "No report yet. Run sudo -i lynis audit system first."
          exit 1
        fi
        exec ${pkgs.gawk}/bin/awk -f ${./lynis-findings.awk} "$report"
      '';
    })
  ];

  # Extend the packaged profile. NixOS updates Lynis with the system.
  environment.etc."lynis/custom.prf".text = ''
    machine-role=${if config.programs.niri.enable then "workstation" else "server"}
    skip-upgrade-test=yes
    upload=no
  '';
}
