repo=/var/lib/nixos-config
enrol=
if [[ $# == 3 && $1 == --enrol && ( $2 == platform || $2 == personal ) && $3 =~ ^[0-9a-f]{40}$ ]]; then
  enrol=$2
  expected=$3
elif (( $# > 1 )) || [[ $# == 1 && $1 != --all ]]; then
  echo "Usage: nixos-update-config [--all | --enrol platform|personal TAG_OBJECT_ID]" >&2
  exit 2
fi
if [[ ${1-} != --all && ! -d $repo ]]; then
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

fail() { echo "$*" >&2; exit 1; }

# Git can start background maintenance. Keep both update locks in this shell.
repo_git() { git --no-replace-objects -C "$repo" "$@" 8>&- 9>&-; }
if [[ -e $repo || -L $repo ]]; then
  [[ -d $repo && ! -L $repo && -O $repo && $(stat -c %a "$repo") == 700 &&
     $(repo_git rev-parse --is-bare-repository) == true && $(repo_git rev-parse --is-shallow-repository) == false ]] ||
    fail "Expected a root-owned, full bare repository at $repo (mode 700). See /etc/nixos/modules/recipes.md."
fi

# Select only vMAJOR.MINOR.PATCH. An invalid newest release is a hard failure.
latest_release() {
  repo_git ls-remote --refs --tags "$1" 'refs/tags/v*' |
    awk -F '\trefs/tags/' '$2 ~ /^v(0|[1-9][0-9]*)([.](0|[1-9][0-9]*)){2}$/ { print $2, $1 }' |
    LC_ALL=C sort -k1,1V | tail -n 1
}

verified_commit() {
  local remote=$1 version=$2 tag=$3 signed name type commit
  signed=$(repo_git -c gpg.openpgp.program=false -c gpg.x509.program=false \
    -c gpg.ssh.program=ssh-keygen -c gpg.ssh.allowedSignersFile="$repo/$remote.allowed_signers" \
    -c gpg.minTrustLevel=fully verify-tag --format='%(tag) %(type) %(object)' "$tag") ||
    fail "$remote: $version requires a trusted SSH tag signature."
  # A server can put a genuine old tag under a new ref. Check its signed name.
  read -r name type commit <<< "$signed"
  [[ $name == "$version" && $type == commit ]] || fail "$remote: expected a signed $version tag directly on a commit."
  echo "$commit"
}

refUpdates=()
releaseChanged=false
stage_release() {
  local remote=$1 ref=refs/nixos/accepted/$1 signers=$repo/$1.allowed_signers
  local previous oldTag oldVersion oldType oldCommit latest version tag commit
  # Never advertise objects from the other repository during negotiation.
  local -a fetch=(-c fetch.negotiationAlgorithm=noop fetch)
  repo_git remote get-url "$remote" >/dev/null || fail "$remote: missing remote."
  [[ -f $signers && ! -L $signers && -O $signers && $(stat -c %a "$signers") == 600 ]] ||
    fail "Expected a root-owned $signers (mode 600)."
  if [[ -z $enrol ]]; then
    previous=$(repo_git for-each-ref --format='%(objectname) %(tag) %(type) %(object)' "$ref")
    read -r oldTag oldVersion oldType oldCommit <<< "$previous"
    [[ $oldType == commit ]] || fail "$remote: missing trusted release. See /etc/nixos/modules/recipes.md."
    fetch=(fetch --negotiation-tip="$oldCommit")
  fi

  latest=$(latest_release "$remote")
  read -r version tag <<< "$latest"
  [[ $tag =~ ^[0-9a-f]{40}$ ]] || fail "$remote: no stable release found."
  if [[ -n $enrol && $tag != "$expected" ]]; then
    fail "$remote: $version does not match the independently confirmed tag ID."
  fi
  repo_git -c fetch.fsckObjects=true "${fetch[@]}" --no-tags --no-recurse-submodules --refmap= \
    "$remote" "refs/tags/$version"
  [[ $(repo_git rev-parse --verify FETCH_HEAD) == "$tag" ]] || fail "$remote: release changed during fetch."

  commit=$(verified_commit "$remote" "$version" "$tag")
  echo "$remote: $version (commit $commit, tag $tag)"
  if [[ -n $enrol ]]; then
    repo_git update-ref "$ref" "$tag" ''
    echo "Trusted starting release recorded. No system changes made."
    return
  fi
  if [[ $tag != "$oldTag" ]]; then
    if [[ $version == "$oldVersion" ]] || ! printf '%s\n' "$oldVersion" "$version" | LC_ALL=C sort -V -C; then
      fail "$remote: refusing an older or replaced release (accepted $oldVersion)."
    fi
    repo_git merge-base --is-ancestor "$oldCommit" "$commit" ||
      fail "$remote: $version does not descend from $oldVersion."
    releaseChanged=true
  fi
  refUpdates+=("update $ref $tag $oldTag")

  # Only export managed paths from the exact verified commit.
  local target=$2 path
  shift 2
  for path in "$@"; do rm -rf -- "${target:?}/${path:?}"; done
  repo_git archive "$commit" "$@" | tar --no-same-owner --no-same-permissions -xf - -C "$target"
}

if [[ -n $enrol ]]; then
  stage_release "$enrol"
  exit 0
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

if [[ -d $repo ]]; then
  echo "Checking signed configuration releases..."
  stage_release platform candidate modules
  if repo_git remote get-url personal >/dev/null 2>&1; then
    if [[ ! -d before/personal/hosts/development || -L before/personal || -L before/personal/hosts ]]; then
      echo "Install the personal development profile first."
      exit 1
    fi
    stage_release personal candidate/personal home hosts/development
  fi
else
  echo "Using local configuration. Git updates are not set up."
fi

upgradeSources=false
if LESSSECURE=1 git diff --no-index -- before candidate; then
  if $releaseChanged; then
    echo "New release with no changes to managed files."
  elif ! $upgradeChannels; then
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
  if [[ $1 == switch ]]; then
    if $upgradeSources; then mv -T --exchange candidate /etc/nixos; fi
    if $upgradeChannels && [[ ! $channels -ef $profile ]]; then
      nix-env --profile "$profile" --set "$channels" ||
        echo "Could not restore the desktop channels at $channels. Check the root profile." >&2
    fi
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
if (( ${#refUpdates[@]} )); then
  # Advance both sources together, conditional on the releases we reviewed.
  printf '%s\n' "${refUpdates[@]}" | repo_git update-ref --stdin
fi
trap - EXIT
if $upgradeSources; then
  rm -rf before result desktop
  mv candidate previous
  echo "Previous configuration: $work/previous"
else
  rm -rf -- "$work"
fi
