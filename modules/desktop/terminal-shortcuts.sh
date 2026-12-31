case ${1:-} in
  tmux)
    keys=(list-keys -N -T root -P "" \; list-keys -N -T prefix)
    if ! rows=$(tmux -N "${keys[@]}" 2>/dev/null); then
      # With no running server, read only the shared keys, never user plugins.
      dir=$(mktemp -d)
      trap 'rm -rf -- "$dir"' EXIT
      rows=$(tmux -S "$dir/socket" -f "$TMUX_CONFIG" start-server \; "${keys[@]}")
    fi
    ;;
  herdr)
    file=${HERDR_CONFIG_PATH:-${XDG_CONFIG_HOME:-$HOME/.config}/herdr/config.toml}
    # Show the declared bindings. Herdr's own help includes its built-ins.
    # shellcheck disable=SC2016
    rows=$(jaq --from toml -r '
      .keys | .prefix as $prefix
      | ((del(.command, .indexed) | to_entries[] | {key: .value, description: (.key | gsub("_"; " "))}),
         .command[]?)
      | ([.key] | flatten[] | select(. != "") | sub("^prefix\\+"; $prefix + " → "))
        + "    ·    " + (.description // .command)
    ' "$file")
    ;;
  *) exit 2 ;;
esac
walker --dmenu --placeholder="$1 shortcuts" <<< "$rows" >/dev/null || exit 0
