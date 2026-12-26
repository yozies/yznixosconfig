# The keyboard shortcuts and the application launcher use the same windows.
windows=$(niri msg --json windows)
if [[ ${1:-} == herdr ]]; then
  id=$(jq -r 'first(.[] | select(.app_id == "herdr") | .id) // empty' <<< "$windows")
  if [[ -n $id ]] && niri msg action focus-window --id "$id"; then exit 0; fi
fi

# Only follow a local Foot window. Never interpret a terminal title as a path.
terminal_directory() {
  local pid child
  pid=$(jq -er '.[] | select(.is_focused) | .pid' <<< "$windows") || return 1
  [[ /proc/$pid/exe -ef $(command -v foot) ]] || return 1
  child=$(pgrep -o -P "$pid") || return 1
  if [[ /proc/$child/exe -ef ${SHELL:-} ]]; then
    # t and h can also be started from an interactive shell.
    child=$(pgrep -P "$child" -x 'tmux: client|herdr' -o || echo "$child")
  fi
  if [[ /proc/$child/exe -ef $(command -v tmux) ]]; then
    tmux -N list-clients -f "#{==:#{client_pid},$child}" -F '#{pane_current_path}'
  elif [[ /proc/$child/exe -ef $(command -v herdr) ]]; then
    herdr pane current | jq -er '.result.pane.cwd'
  elif [[ /proc/$child/exe -ef ${SHELL:-} ]]; then
    readlink -e "/proc/$child/cwd"
  fi
}

dir=$(terminal_directory 2>/dev/null) || dir=
if [[ ! -d $dir || ! -x $dir ]]; then dir=$HOME; fi
# Spawn with the login environment, without this helper's private PATH.
case ${1:-} in
  foot) command=(foot -D "$dir") ;;
  tmux) command=(foot -D "$dir" --app-id=tmux "${TMUX_WORK[@]}") ;;
  herdr) command=(foot -D "$dir" --app-id=herdr herdr) ;;
  files) command=(cosmic-files "$dir") ;;
  *) echo "Usage: desktop-terminal foot|tmux|herdr|files" >&2; exit 2 ;;
esac
exec niri msg action spawn -- "${command[@]}"
