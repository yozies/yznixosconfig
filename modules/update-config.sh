repo=/var/lib/nixos-config
if (( $# > 1 )) || [[ $# == 1 && $1 != --all ]]; then
  echo "Usage: nixos-update-config [--all]" >&2
  exit 2
fi
if [[ $# == 0 && ! -d $repo ]]; then
  echo "See Configuration updates in /etc/nixos/modules/recipes.md to set up this machine."
  exit 1
fi
if (( EUID != 0 )); then
  exec /run/wrappers/bin/sudo -i /run/current-system/sw/bin/nixos-update-config "$@"
fi
umask 077
exec 8>/run/nixos-update-config.lock
flock -n 8 || { echo "A configuration update is already open."; exit 1; }
umask 022

# Finish the normal security update before contacting any optional source.
if [[ ${1-} == --all ]]; then
  echo "Updating NixOS and installed applications..."
  systemctl --verbose --output=cat start nixos-upgrade.service
  echo "NixOS and application update complete."
fi
if [[ ! -d /etc/nixos || -L /etc/nixos || -e /etc/nixos/.git || -e /etc/nixos/flake.nix ]]; then
  echo "Expected a local /etc/nixos directory installed from an archive."
  exit 1
fi

work=$(mktemp -d /etc/nixos-update.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
cd "$work" || exit 1
cp -a /etc/nixos before
cp -a before candidate

# Stage a separate root channel profile, using the machine's Nix daemon.
# Until the trial is accepted even manual rebuilds see the old modules.
profile=/nix/var/nix/profiles/per-user/root/channels
channels=$(readlink -e "$profile")
upgradeChannels=false
inputs=()
if [[ ${1-} == --all && $DESKTOP_MODULES == true ]]; then
  echo "Checking Home Manager and Stylix..."
  mkdir -p desktop/profiles/per-user/root
  cp "$HOME/.nix-channels" desktop/
  ln -s "$channels" desktop/profiles/per-user/root/channels
  HOME="$work/desktop" NIX_STATE_DIR="$work/desktop" NIX_REMOTE=unix:///nix/var/nix/daemon-socket/socket \
    timeout --kill-after=15s 3m nix-channel --update home-manager stylix --option tarball-ttl 0
  staged=$(readlink -e desktop/profiles/per-user/root/channels)
  for name in home-manager stylix; do
    source=$(readlink -e "$staged/$name") || { echo "Missing $name channel."; exit 1; }
    inputs+=(-I "$name=$source")
    if [[ ! $source -ef $channels/$name ]]; then
      echo "$name: $source"
      upgradeChannels=true
    fi
  done
fi

# Only export managed paths. Hardware, accounts and imports stay local.
fetch() {
  local remote=$1 target=$2
  shift 2
  git -C "$repo" fetch --depth=1 --no-tags "$remote" refs/heads/main
  git -C "$repo" --no-pager log -1 --format="$remote: %H" FETCH_HEAD
  local path
  for path in "$@"; do rm -rf -- "${target:?}/${path:?}"; done
  git -C "$repo" archive FETCH_HEAD "$@" | tar --no-same-owner --no-same-permissions -xf - -C "$target"
}

if [[ -d $repo ]]; then
  echo "Checking configuration repositories..."
  fetch platform candidate modules
  if git -C "$repo" remote get-url personal >/dev/null 2>&1; then
    if [[ ! -d before/personal/hosts/development || -L before/personal || -L before/personal/hosts ]]; then
      echo "Install the personal development profile first."
      exit 1
    fi
    fetch personal candidate/personal home hosts/development
  fi
else
  echo "Using local configuration. Git updates are not set up."
fi

upgradeSources=false
if LESSSECURE=1 git diff --no-index -- before candidate; then
  if ! $upgradeChannels; then
    echo "Configuration is already up to date."
    exit 0
  fi
else
  test "$?" = 1
  upgradeSources=true
fi
read -rp "Build and test these changes? [y/N] " reply
[[ $reply == [yY] ]] || exit 0
previous=$(readlink -e /run/current-system)
nixos-rebuild build -I "nixos-config=$work/candidate/configuration.nix" "${inputs[@]}"
system=$(readlink -e result)

# Let daily upgrades run during the download, review and build. Never
# switch over a newer generation or an outstanding test or boot change.
exec 9<"$UPGRADE_STATE/config.lock"
flock -n 9 || { echo "System update in progress. Try again afterwards."; exit 1; }
if [[ ! $channels -ef $profile || ! $previous -ef /run/current-system || ! $previous -ef /nix/var/nix/profiles/system ]]; then
  echo "Channels or system generations changed. Check them before retrying."
  exit 1
fi
diff -qr --no-dereference before /etc/nixos

restore() {
  if [[ $1 == switch ]] && $upgradeSources; then
    mv -T --exchange candidate /etc/nixos
  fi
  echo "Restoring previous system."
  nixos-rebuild "$1" --store-path "$previous"
  rm -rf -- "$work"
}
trap 'restore test' EXIT
# A closed terminal can't carry the rollback's output.
trap 'trap "" HUP TERM; exec </dev/null >>"$work/restore.log" 2>&1; exit 1' HUP TERM
nixos-rebuild test --store-path "$system"
read -rt 300 -p "Keep this system? [y/N, 5 minutes] " reply || exit 0
[[ $reply == [yY] ]] || exit 0
diff -qr --no-dereference before /etc/nixos

# Once confirmed, finish the exchange and switch even if the terminal closes.
trap '' HUP INT TERM
if $upgradeSources; then mv -T --exchange candidate /etc/nixos; fi
trap 'restore switch' EXIT
nixos-rebuild switch --store-path "$system"
if $upgradeChannels; then nix-env --profile "$profile" --set "$staged"; fi
trap - EXIT
if $upgradeSources; then
  rm -rf before result desktop
  mv candidate previous
  echo "Previous configuration: $work/previous"
else
  rm -rf -- "$work"
fi
