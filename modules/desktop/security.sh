boot=$(sbctl status --json | jq -er '
  if .setup_mode == true then "⚠  Disabled (setup mode)"
  elif .secure_boot == true and .setup_mode == false then "✓  Enabled"
  elif .secure_boot == false then "⚠  Disabled"
  else empty end
') || boot="?  Unknown"

# Follow the mounted root, not an unrelated encrypted drive.
disk="?  Unknown"
if root=$(findmnt -nro SOURCE --nofsroot /) &&
   version=$(lsblk -srno FSVER --filter 'FSTYPE == "crypto_LUKS"' "$root"); then
  case $version in
    2) disk="✓  LUKS2" ;;
    1) disk="⚠  LUKS1" ;;
    *) disk="⚠  LUKS2 not detected" ;;
  esac
fi

unit_status() {
  local state
  state=$(systemctl show -P ActiveState "$1") || { echo "?  Unknown"; return; }
  if [[ $state == active ]]; then echo "✓  $2"; else echo "⚠  ${state^}"; fi
}

# A scheduled timer can still have failed or missed its last run.
upgrade=/var/lib/nixos-upgrade
if [[ -e $upgrade/overdue ]]; then
  updates="⚠  Overdue"
elif [[ -e $upgrade/failed || -e $upgrade/first-failure ]]; then
  updates="⚠  Last run failed"
else
  updates=$(unit_status nixos-upgrade.timer Scheduled)
fi

# SSH is a host choice. A TPM is optional, including on virtual machines.
ssh="?  Unknown"
if running=$(systemctl list-units --no-legend --state=active,reloading sshd.service sshd.socket); then
  if [[ -n $running ]]; then ssh="•  Active"; else ssh="–  Inactive"; fi
fi
if systemd-analyze --quiet has-tpm2; then
  tpm="•  Available"
elif [[ -e /dev/tpm0 ]]; then
  tpm="–  Limited support"
else
  tpm="–  Not detected"
fi

# Dedicated machines restrict execution of sudo to administrators.
sudo=/run/wrappers/bin/sudo
audit=()
if [[ -x $sudo ]]; then
  if [[ -f /var/log/lynis-report.dat ]]; then
    audit+=("Last security audit" "›  Review findings")
  fi
  audit+=("Full security audit" "›  Run Lynis with sudo")
fi

choice=$(printf '%s\t\t\t%s\n' \
  "UEFI Secure Boot" "$boot" \
  "Root encryption" "$disk" \
  "Firewall service" "$(unit_status "$FIREWALL_UNIT" Active)" \
  "System updates" "$updates" \
  "Incoming SSH" "$ssh" \
  "TPM 2.0 support" "$tpm" \
  "Service isolation" "›  View exposure scores" \
  "${audit[@]}" |
  desktop-menu --dmenu --placeholder="Security   ·   Enter for details") || exit 0

label=${choice%%$'\t'*}
report() { exec foot --hold --title="$label" "$@"; }
case $label in
  "UEFI Secure Boot") report sbctl status ;;
  "Root encryption") report lsblk --inverse -o NAME,TYPE,FSTYPE,FSVER,SIZE,MOUNTPOINTS ${root:+"$root"} ;;
  "Firewall service") report systemctl --no-pager status "$FIREWALL_UNIT" ;;
  "System updates") exec nixos-updates ;;
  "Incoming SSH") report systemctl --no-pager list-units --all sshd.service sshd.socket ;;
  "TPM 2.0 support") report systemd-analyze has-tpm2 ;;
  "Service isolation") report systemd-analyze --no-pager security ;;
  "Last security audit") report "$sudo" -i /run/current-system/sw/bin/lynis-findings ;;
  "Full security audit") report "$sudo" -i /run/current-system/sw/bin/lynis audit system ;;
esac
