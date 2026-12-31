# Shortcuts and application entries use the same tmux session and Herdr window.
case ${1:-} in
  tmux) exec niri msg action spawn -- foot --app-id=tmux "${TMUX_WORK[@]}" ;;
  herdr)
    id=$(niri msg --json windows | jq -r 'first(.[] | select(.app_id == "herdr") | .id) // empty')
    if [[ -n $id ]] && niri msg action focus-window --id "$id"; then exit 0; fi
    exec niri msg action spawn -- foot --app-id=herdr herdr
    ;;
  *) echo "Usage: desktop-terminal tmux|herdr" >&2; exit 2 ;;
esac
