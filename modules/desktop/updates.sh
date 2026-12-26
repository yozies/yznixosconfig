unit=nixos-upgrade.service

# A oneshot service can report Result=success even before its first run.
# Ask the system manager's journal for a completed start, including past boots.
last=$(journalctl --system --quiet --no-pager -n 1 -o short-iso \
  _PID=1 "UNIT=$unit" JOB_TYPE=start JOB_RESULT=done) || last=
if [[ -n $last ]]; then
  last=$(date -d "${last%% *}" '+%a %d %b, %H:%M')
fi

next=$(systemctl show --timestamp=unix -P NextElapseUSecRealtime nixos-upgrade.timer)
if [[ $next == @* ]]; then
  schedule="Next run: $(date -d "$next" '+%a %d %b, %H:%M')"
elif systemctl is-active --quiet nixos-upgrade.timer; then
  schedule="Automatic updates on"
else
  schedule="Automatic updates off"
fi

# Attach to a scheduled run or pending retry rather than starting another.
state=$(systemctl show -P SubState "$unit")
case $state in
  dead|failed)
    action="Update NixOS and applications"
    if [[ $state == failed ]]; then action="Retry failed update"; fi
    entries=("Update everything" "$action")
    command=(systemctl --verbose --output=cat start "$unit")
    ;;
  *)
    action="Follow update in progress"
    if [[ $state == auto-restart* ]]; then action="Follow pending retry"; fi
    entries=("$action")
    command=(journalctl --unit="$unit" --output=cat --follow)
    ;;
esac

configAction="Update configuration only"
if [[ ! -d /var/lib/nixos-config ]]; then configAction="Set up configuration updates"; fi
choice=$(printf '%s\n' "${entries[@]}" "$configAction" "View update log" "System generations" "Package changes" |
  desktop-menu --dmenu \
    --placeholder="Last success: ${last:-No record}    ·    $schedule") || exit 0

case $choice in
  "Update everything") exec foot --hold --title="$choice" nixos-update-config --all ;;
  "$action") exec foot --hold --title="$action" "${command[@]}" ;;
  "Set up configuration updates") exec foot --title="$choice" less '+/^## Configuration updates' "$RECIPES" ;;
  "Update configuration only") exec foot --hold --title="$choice" nixos-update-config ;;
  "View update log") exec foot --title="Update log" journalctl --unit="$unit" --no-hostname --pager-end ;;
  "System generations") exec foot --hold --title="System generations" nixos-rebuild list-generations ;;
  "Package changes") exec foot --title="$choice" bash -c '
    {
      echo "Package changes between retained system generations (oldest first)"
      nix --extra-experimental-features nix-command profile diff-closures \
        --profile /nix/var/nix/profiles/system
    } | less -R +G' ;;
esac
