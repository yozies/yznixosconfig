case ${1:-} in
  tmux) [[ -n ${TMUX_PANE:-} ]] || { echo "Run tdl inside tmux." >&2; exit 1; } ;;
  herdr) [[ -n ${HERDR_PANE_ID:-} ]] || { echo "Run hdl inside Herdr." >&2; exit 1; } ;;
  *) echo "Usage: terminal-layout tmux|herdr [tool [second-tool]]" >&2; exit 2 ;;
esac

editor=${EDITOR:-nano}
tools=("${@:2}")
if (( ${#tools[@]} == 0 )); then tools=("${DEV_LAYOUT_TOOL:-btm}"); fi
if (( ${#tools[@]} > 2 )) || ! type -P "$editor" >/dev/null; then
  echo "Choose an installed editor (EDITOR=$editor) and up to two tools." >&2
  exit 2
fi
# Expand only the platform's OpenCode shortcut. Herdr types each command
# into a shell, so validate every program name before splitting any panes.
for i in "${!tools[@]}"; do
  if [[ ${tools[i]} == c ]]; then tools[i]=opencode; fi
  tool=${tools[i]}
  if [[ ! $tool =~ ^[[:alnum:]_][[:alnum:]_.+-]*$ ]] || ! type -P "$tool" >/dev/null; then
    echo "Expected an installed program name: $tool" >&2
    exit 2
  fi
done

# Keep focus in the original pane, even if a different tab becomes active.
case $1 in
  tmux)
    tmux split-window -t "$TMUX_PANE" -c "$PWD" -d -v -l 20%
    right=$(tmux split-window -t "$TMUX_PANE" -c "$PWD" -d -h -l 35% -P -F '#{pane_id}' "${tools[0]}")
    if (( ${#tools[@]} == 2 )); then
      tmux split-window -t "$right" -c "$PWD" -d -v "${tools[1]}"
    fi
    ;;
  herdr)
    split() {
      herdr pane split "$1" --cwd "$PWD" --no-focus --direction "$2" --ratio "$3" |
        "$JQ" -er '.result.pane.pane_id'
    }
    split "$HERDR_PANE_ID" down 0.8 >/dev/null
    right=$(split "$HERDR_PANE_ID" right 0.65)
    if (( ${#tools[@]} == 2 )); then
      lower=$(split "$right" down 0.5)
      herdr pane run "$lower" "${tools[1]}" >/dev/null
    fi
    herdr pane run "$right" "${tools[0]}" >/dev/null
    ;;
esac

case ${editor##*/} in
  nvim|vim) exec "$editor" . ;;
  *) exec "$editor" ;;
esac
