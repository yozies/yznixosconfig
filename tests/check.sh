#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

usage() { echo "Usage: $0 server|workstation [--via-ssh HOST]" >&2; exit 2; }
case ${1:-} in
  server) starter=server-configuration.nix ;;
  workstation) starter=configuration.nix ;;
  *) usage ;;
esac

if [[ $# == 3 && $2 == --via-ssh ]]; then
  # Send the working contents of tracked inputs only. The caller owns SSH setup.
  git ls-files -z -- .gitattributes "$starter" disk-config.nix home.nix installer.nix RECOVERY.md modules tests |
    tar -cf - --no-recursion --null -T - |
    ssh -o BatchMode=yes -o StrictHostKeyChecking=yes -- "$3" "role=$1" '
      set -eu
      work=$(mktemp -d)
      trap "rm -rf -- \"\$work\"" EXIT
      tar -xf - -C "$work"
      "$work/tests/check.sh" "$role"
    '
  exit
fi
[[ $# == 1 ]] || usage

if [[ $1 == server ]]; then
  # A server must evaluate with just the NixOS channel.
  nixpkgs=$(nix-instantiate --find-file nixpkgs)
  export NIX_PATH="nixpkgs=$nixpkgs"
fi

# Exercise git archive on the working sources in a disposable repository.
# A fixed timestamp keeps the test generation reusable between runs.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/source" "$work/starter"
cp -R .gitattributes disk-config.nix modules "$work/source/"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
git init -q --object-format=sha1 "$work/source"
git -C "$work/source" add .
revision=$(
  cd "$work/source"
  export GIT_AUTHOR_DATE=2000-01-01T00:00:00Z GIT_COMMITTER_DATE=2000-01-01T00:00:00Z
  git -c user.name=Test -c user.email=test@example.org commit-tree "$(git write-tree)" -m 'Test archive'
)
git -C "$work/source" archive "$revision" | tar -xf - -C "$work/starter"
for tree in "$work/source" "$work/starter"; do
  sed -i 's/<disk-id>/virtio-test/' "$tree/disk-config.nix"
  cp tests/hardware-configuration.nix "$tree/"
  cp "$starter" "$tree/configuration.nix"
done

# Exercise the optional SSH configuration with a disposable public key.
# Discard the private half before evaluating anything and never activate the build.
ssh-keygen -q -t ed25519 -N '' -C test -f "$work/test"
rm "$work/test"
args=(tests/systems.nix -I "starter=$work/starter" -I "fixture=$work" --argstr role "$1")
for system in stock withSSH; do
  echo "Building $1: $system"
  nix-build "${args[@]}" -A "$system" --out-link "$work/$system"
done

echo "Checking archived and unstamped configuration revisions"
test "$("$work/stock/sw/bin/nixos-version" --configuration-revision)" = "$revision"
if "$work/withSSH/sw/bin/nixos-version" --configuration-revision 2>/dev/null; then
  echo "Working tree unexpectedly reports a configuration revision" >&2
  exit 1
fi

echo "Checking administrator-managed SSH access"
grep -Fxqf "$work/test.pub" "$work/withSSH/etc/ssh/authorized_keys.d/operator"
grep -Fxq 'AuthorizedKeysFile /etc/ssh/authorized_keys.d/%u' "$work/withSSH/etc/ssh/sshd_config"

echo "Checking the Lynis profile and handling of incomplete audits"
# Even `lynis show settings` can overwrite the caller's report.
test -x "$work/stock/sw/bin/lynis"
test -x "$work/stock/sw/bin/lynis-findings"
grep -Fxq "machine-role=$1" "$work/stock/etc/lynis/custom.prf"
grep -Fxq 'upload=no' "$work/stock/etc/lynis/custom.prf"
cat > "$work/report" <<'EOF'
report_datetime_end=2026-12-23 04:00:00
lynis_tests_done=2
warning[]=TEST-1|Check firewall|-|-|
suggestion[]=TEST-2|Review settings|-|-|
EOF
findings=$work/starter/modules/security/lynis-findings.awk
if awk -f "$findings" "$work/report" > "$work/summary"; then
  echo "Accepted an incomplete Lynis report" >&2
  exit 1
fi
echo 'finish=true' >> "$work/report"
awk -f "$findings" "$work/report" > "$work/summary"
grep -Fq 'TEST-1  Check firewall' "$work/summary"
grep -Fq 'TEST-2  Review settings' "$work/summary"

echo "Building Disko scripts without running them and checking offline source retention"
layout=$work/starter/disk-config.nix
nix-build '<nixpkgs/nixos>' -I "nixos-config=$layout" --no-out-link \
  -A config.system.build.formatMount -A config.system.build.mount
nix-store --query --requisites "$work/stock" > "$work/closure"
disko=$(nix-instantiate --eval --raw "$layout" -A system.extraDependencies.0)
grep -Fxq "$disko" "$work/closure"

echo "Evaluating an encrypted data disk, optional swap file and Restic backups"
nix-instantiate "${args[@]}" -A additionalStorage --eval --strict

echo "Checking update failures and recovery"
nix-build "${args[@]}" -A updates --no-out-link

echo "Checking signed configuration releases and trial rollback"
nix-build "${args[@]}" -A releases --no-out-link

if [[ $1 == server ]]; then
  echo "Evaluating the installer ISO, platform archive and offline repair tools"
  cp installer.nix RECOVERY.md "$work/"
  git -C "$work/source" archive -o "$work/platform.tar" "$revision"
  nix-instantiate --eval --strict tests/installer.nix -I "media=$work"
else
  "$work/stock/sw/bin/niri" validate -c "$work/stock/etc/niri/config.kdl"
  test ! -e "$work/stock/sw/bin/xwayland-satellite"
  echo "Checking OpenCode permissions in the build sandbox"
  nix-build "${args[@]}" -A openCode --no-out-link
  echo "Validating the generated Foot, Herdr and tmux configurations"
  (
    profile=$(nix-build "${args[@]}" -A operatorHome --no-out-link)
    desktopConfig="$profile/home-files/.config"
    userBin="$work/stock/etc/profiles/per-user/operator/bin"
    export HOME="$work/home"
    mkdir -m 700 "$HOME"
    "$userBin/opencode" --version
    "$work/stock/sw/bin/foot" --check-config --config="$desktopConfig/foot/foot.ini"
    export HERDR_CONFIG_PATH="$desktopConfig/herdr/config.toml"
    test -s "$HERDR_CONFIG_PATH"
    "$work/stock/sw/bin/herdr" config check
    # Load both layers in startup order. Home Manager's own defaults would
    # otherwise silently reset the machine's terminal type and key mode.
    tmuxOptions=$("$work/stock/sw/bin/tmux" -S "$work/tmux.sock" -f /dev/null start-server \; \
      source-file "$work/stock/etc/tmux.conf" "$desktopConfig/tmux/tmux.conf" \; \
      show-options -gv default-terminal \; show-options -gwv mode-keys \; show-options -gv prefix)
    [[ $tmuxOptions == $'tmux-256color\nvi\nC-Space' ]]

    echo "Checking layout tools against the account's PATH"
    for app in tmux herdr; do
      # Keep both clients out of reach. The helper's private jq must not
      # qualify as a user tool or lead to an attempted split.
      status=0
      message=$(PATH="$work/empty" EDITOR="$work/stock/sw/bin/true" TMUX_PANE=%1 HERDR_PANE_ID=1 \
        "$work/stock/sw/bin/terminal-layout" "$app" jq 2>&1) || status=$?
      [[ $status == 2 && $message == "Expected an installed program name: jq" ]]
    done

    echo "Checking shortcut search without starting sessions or loading plugins"
    export XDG_RUNTIME_DIR="$HOME/run"
    mkdir -m 700 "$XDG_RUNTIME_DIR"
    shortcuts="$work/stock/sw/bin/terminal-shortcuts"
    for app in tmux herdr; do
      keys=$(XDG_CONFIG_HOME="$desktopConfig" "$shortcuts" "$app" --print)
      [[ $keys == *"Ctrl+Space → Alt+D"*"Open development layout"* ]]
      [[ $keys == *"Open folder"* && $keys == *"Update everything"* ]]
      if [[ $app == herdr ]]; then
        [[ $keys == *"Ctrl+Space → Shift+G"*"New worktree"* ]]
      fi
    done
    # Herdr supplies the worktree binding. An account can also unbind it.
    printf '[keys]\nprefix = "ctrl+a"\nnew_worktree = ""\n' > "$HOME/herdr.toml"
    keys=$(HERDR_CONFIG_PATH="$HOME/herdr.toml" "$shortcuts" herdr --print)
    [[ $keys == *"Ctrl+A → W"*"Workspace picker"* && $keys != *"New worktree"* ]]
    mkdir -p "$HOME/.config/tmux"
    cat > "$HOME/.config/tmux/tmux.conf" <<'EOF'
run-shell 'touch "$HOME/plugin-started"'
set -g prefix C-a
bind -N "Choose project" j choose-tree
unbind u
EOF
    keys=$(XDG_CONFIG_HOME="$HOME/.config" TMUX_TMPDIR="$HOME" "$shortcuts" tmux --print)
    [[ $keys == *"Ctrl+A → J"*"Choose project"* && ! -e $HOME/plugin-started ]]
    [[ $keys != *"Open folder"* && $keys != *"Update everything"* ]]

    echo "Checking Walker's menu and application results with a private Elephant socket"
    elephant="$userBin/elephant"
    env -i HOME="$HOME" PATH="$work/stock/sw/bin" XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" \
      XDG_CONFIG_HOME="$desktopConfig" XDG_CONFIG_DIRS="$HOME/empty" \
      XDG_CURRENT_DESKTOP=niri XDG_DATA_DIRS="$work/stock/sw/share" \
      "$elephant" >"$work/elephant.log" 2>&1 &
    pid=$!
    trap 'kill "$pid" 2>/dev/null || true; wait "$pid" || true' EXIT
    # The symbols index loads asynchronously after the socket opens.
    for ((i=0; i<100; i++)); do
      [[ -S $XDG_RUNTIME_DIR/elephant/elephant.sock ]] && grep -q 'symbols/emojis' "$work/elephant.log" && break
      kill -0 "$pid" || { cat "$work/elephant.log" >&2; exit 1; }
      sleep 0.05
    done
    ((i < 100)) || { cat "$work/elephant.log" >&2; exit 1; }
    [[ $("$elephant" query --json 'symbols;woman technologist;1') == *'👩‍💻'* ]]
    [[ $("$elephant" query --json 'symbols;united kingdom;1') == *'🇬🇧'* ]]
    results=$("$elephant" query --json 'desktopapplications,menus;text;10')
    [[ $results == *"COSMIC Text Editor"* && $results == *"Copy text from screen"* ]]
    [[ $("$elephant" query --json 'desktopapplications,menus;ocr;1') == *"Copy text from screen"* ]]
    [[ $("$elephant" query --json 'desktopapplications,menus;secure boot;1') == *'"text":"Security"'* ]]
    [[ $("$elephant" query --json 'desktopapplications,menus;lynis;1') == *'"text":"Security"'* ]]
    [[ $("$elephant" query --json 'desktopapplications,menus;package changes;1') == *'"text":"System Updates"'* ]]
    [[ $("$elephant" query --json 'desktopapplications,menus;tmux shortcuts;1') == *"tmux shortcuts"* ]]
    [[ $("$elephant" query --json 'desktopapplications,menus;herdr shortcuts;1') == *"Herdr shortcuts"* ]]
    test -x "$work/stock/sw/bin/nixos-security"
    [[ $("$elephant" query --json 'menus:desktop;;10') == *"menus:capture:"* ]]
    [[ $("$elephant" query --json 'menus:desktop;;10') == *"menus:setup:"* ]]
    setup=$("$elephant" query --json 'menus:setup;;10')
    [[ $setup == *"Network settings"* && $setup == *"Keyboard layout"* && $setup == *"Backups"* ]]
    [[ $("$elephant" query --json 'desktopapplications,menus;wifi;1') == *"Network settings"* ]]
    [[ $("$elephant" query --json 'menus:setup;wiremix;1') == *"Audio mixer"* ]]
    test -x "$work/stock/sw/bin/wiremix"
    test ! -e "$work/stock/sw/bin/bluetui"
  )
  echo "Checking default applications in the built desktop"
  (
    # Resolve desktop entries and their commands without the caller's profile.
    export XDG_CURRENT_DESKTOP=niri PATH="$work/stock/sw/bin"
    export XDG_CONFIG_HOME="$work/empty" XDG_DATA_HOME="$work/empty"
    export XDG_CONFIG_DIRS="$work/stock/etc/xdg" XDG_DATA_DIRS="$work/stock/sw/share"
    check_handler() {
      local actual
      actual=$(xdg-mime query default "$1")
      if [[ $actual != "$2.desktop" ]]; then
        echo "$1: expected $2.desktop, found '$actual'" >&2
        exit 1
      fi
    }
    check_handler inode/directory com.system76.CosmicFiles
    check_handler x-scheme-handler/https firefox
    check_handler text/plain com.system76.CosmicEdit
    check_handler application/pdf org.gnome.Papers
    check_handler image/png org.gnome.Loupe
    check_handler audio/mpeg com.system76.CosmicPlayer
    check_handler video/mp4 com.system76.CosmicPlayer
    check_handler application/zip peazip
  )

  echo "Checking automatic upgrades with broken desktop channels"
  # A warm store can hide missing evaluation inputs until garbage collection.
  stylixPkgs=$(nix-instantiate --eval --raw -E '(import <stylix>).inputs.nixpkgs.outPath')
  schemes=$(nix-instantiate --eval --raw -E '(import <nixpkgs> {}).base16-schemes.outPath')
  for input in "$stylixPkgs" "$schemes"; do
    if ! grep -Fxq "$input" "$work/closure"; then
      echo "Workstation does not retain Stylix input: $input" >&2
      exit 1
    fi
  done

  flags=$(nix-build "${args[@]}" -A upgradeFlags --no-out-link)
  mapfile -t upgrade < "$flags"
  for channel in home-manager stylix; do
    mkdir -p "$work/broken/$channel"
    echo 'throw "unreviewed desktop module"' > "$work/broken/$channel/default.nix"
  done
  nixpkgs=$(nix-instantiate --find-file nixpkgs)
  rebuilt=$(NIX_PATH="nixpkgs=$nixpkgs:$work/broken" \
    nix-build "${args[@]}" "${upgrade[@]}" -A stock --no-out-link)
  test "$rebuilt" = "$(readlink -f "$work/stock")"

  for system in specialized privileged personal; do
    echo "Evaluating $system"
    nix-instantiate "${args[@]}" -A "$system" --eval --strict
  done
fi

echo "Checking rejected configurations"
nix-instantiate "${args[@]}" -A rejected --eval --strict
