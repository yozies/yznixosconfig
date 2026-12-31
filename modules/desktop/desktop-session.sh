case ${1:-} in
  # Stop graphical services before Niri, keeping other logins (including SSH).
  logout) label="Log out"; command=(--user start niri-shutdown.target) ;;
  restart) label="Restart"; command=(reboot) ;;
  shutdown) label="Shut down"; command=(poweroff) ;;
  *) echo "Usage: desktop-session logout|restart|shutdown" >&2; exit 2 ;;
esac

choice=$(printf '%s\nCancel\n' "$label" |
  walker --dmenu --maxheight=120 --placeholder="$label now?") || exit 0
[[ $choice == "$label" ]] || exit 0
exec systemctl "${command[@]}"
