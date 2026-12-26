config=${XDG_CONFIG_HOME:-$HOME/.config}

tmux_shortcuts() {
  # Read only the annotated bindings. Starting a temporary tmux with the
  # user's plugins could trigger session restoration just to show this menu.
  local files=("$TMUX_CONFIG")
  if [[ -f $config/tmux/tmux.conf ]]; then files+=("$config/tmux/tmux.conf"); fi
  # Keep quoted notes together. The last binding for a key wins, including
  # when the account unbinds a machine shortcut or replaces its description.
  gawk '
    BEGIN { FPAT = "\"[^\"]*\"|\047[^\047]*\047|[^ \t]+" }
    function unquote(s) { return s ~ /^["\047]/ ? substr(s, 2, length(s)-2) : s }
    function key(k) {
      k = unquote(k)
      if (k ~ /^[A-Z]$/) return "Shift+" k
      gsub(/C-/, "Ctrl+", k); gsub(/M-/, "Alt+", k); gsub(/S-/, "Shift+", k)
      if (k ~ /(^|[+])[a-z]$/) sub(/.$/, toupper(substr(k, length(k))), k)
      return k
    }
    $1 ~ /^set(-option)?$/ && $3 ~ /^prefix2?$/ { prefix[$3] = key($4) }
    $1 ~ /^(un)?bind(-key)?$/ {
      table = "prefix"; note = ""
      for (i = 2; $i ~ /^-/; i++) {
        if ($i == "-n") table = "root"
        else if ($i == "-T") table = $(++i)
        else if ($i == "-N") note = unquote($(++i))
      }
      if ($i == "\\" && getline > 0) i = 1
      if (table ~ /^copy-mode/) table = "Copy mode"
      combo = (table == "root" ? "" : table " → ") key($i)
      if (!(combo in notes)) order[++count] = combo
      notes[combo] = note
    }
    END {
      print prefix["prefix"] "    ·    Prefix"
      if (prefix["prefix2"] && prefix["prefix2"] != "None") print prefix["prefix2"] "    ·    Alternate prefix"
      for (i = 1; i <= count; i++) {
        combo = order[i]; note = notes[combo]
        sub(/^prefix → /, prefix["prefix"] " → ", combo)
        if (note != "") print combo "    ·    " note
      }
    }
  ' "${files[@]}"
}

herdr_shortcuts() {
  local file=${HERDR_CONFIG_PATH:-$config/herdr/config.toml}
  # Account settings take precedence, including alternate and unbound keys.
  if [[ ! -f $file ]]; then file=/dev/null; fi
  # shellcheck disable=SC2016 # $defaults and $prefix belong to jaq.
  jaq --from toml --slurpfile defaults "$HERDR_KEYS" -r '
    def title: (.[0:1] | ascii_upcase) + .[1:];
    def chord: split("+") | map(title) | join("+");
    def action_name: sub("^navigate_"; "navigate_mode:_") | split("_") | join(" ") | title;
    .keys = $defaults[0] + .keys
    | (.keys.prefix | chord) as $prefix
    | ((.keys | to_entries[] | select(.key != "command" and .key != "indexed")
        | {key: .value, description: (.key | action_name)}), .keys.command[]?)
    | (([.key] | flatten[] | select(. != "") | chord | sub("^Prefix\\+"; $prefix + " → "))
       + "    ·    " + (.description // "Custom command"))
  ' "$file"
}

case ${1:-} in
  tmux) title=tmux ;;
  herdr) title=Herdr ;;
  *) exit 2 ;;
esac
rows=$("${1}_shortcuts")
if [[ ${2:-} == --print ]]; then
  printf '%s\n' "$rows"
else
  desktop-menu --dmenu --placeholder="$title shortcuts" <<< "$rows" >/dev/null || exit 0
fi
