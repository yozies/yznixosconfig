# Run the picker in a popup. Cancelling it leaves the current tab alone.
case ${1:-}:${2:-} in
  tmux:folder|herdr:folder)
    if [[ -d ${PROJECTS_DIR:-} ]]; then cd -- "$PROJECTS_DIR" || exit 1; fi
    IFS= read -r -d '' dir < <(
      find . -mindepth 1 -maxdepth 1 -type d ! -name '.*' -print0 |
        fzf --read0 --print0 --prompt='Folder > '
    ) || exit 0
    cd -- "$dir" || exit 1
    if [[ $1 == tmux ]]; then exec tmux new-window -c "$PWD"; fi
    exec herdr tab create --cwd "$PWD" --focus >/dev/null
    ;;
  herdr:layout) command="terminal-layout herdr" ;;
  herdr:updates) command="sudo systemctl --verbose --output=cat start nixos-upgrade.service" ;;
  *) exit 2 ;;
esac

# Target only the fresh tab, even if focus moves during startup.
pane=$(herdr tab create --cwd "$PWD" --focus | jq -er '.result.root_pane.pane_id')
herdr pane run "$pane" "$command" >/dev/null
