# shellcheck shell=bash
# Exercise the interactive updater with real Git repositories and SSH signatures.
# Redirect all live paths and simulate the NixOS commands inside the build directory.
set -Eeuo pipefail
: "${updater:?}" "${out:?}"
export root=$PWD/fixture
export HOME=$root/home UPGRADE_STATE=$root/state DESKTOP_MODULES=false
export LC_ALL=C GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0
repo=$root/var/lib/nixos-config
live=$root/etc/nixos
profiles=$root/nix/var/nix/profiles
mkdir -p "$HOME" "$UPGRADE_STATE" "$profiles/per-user/root" "$root/run" \
  "$live/personal/hosts/development" "$root/old" "$root/new" \
  "$root"/{channels,staged}/{home-manager,stylix}
touch "$UPGRADE_STATE/config.lock" "$live/configuration.nix" "$HOME/.nix-channels"
ln -s "$root/old" "$profiles/system"
ln -s "$root/old" "$root/run/current-system"
ln -s "$root/channels" "$profiles/per-user/root/channels"
sed -e "s|/var/lib/nixos-config|$repo|g" -e "s|/etc/nixos|$live|g" \
  -e "s|/nix/var/nix/profiles|$profiles|g" -e "s|/run/|$root/run/|g" \
  -e 's/(( EUID != 0 ))/false/' "$updater" > "$root/update"

systemctl() {
  [[ $* == "--verbose --output=cat start nixos-upgrade.service" ]] || return 1
  touch "$root/daily"
}
nixos-rebuild() {
  echo "$1 ${3##*/}" >> "$root/actions"
  case $1 in
    build)
      [[ $3 == "nixos-config=$PWD/candidate/configuration.nix" && ${fault-} != build ]] || return 1
      ln -s "$root/new" result
      ;;
    test|switch)
      ln -sfn "$3" "$root/run/current-system"
      if [[ $1 == switch ]]; then ln -sfn "$3" "$root/nix/var/nix/profiles/system"; fi
      [[ ${fault-} != "$1" || $3 == "$root/old" ]]
      ;;
    *) return 1 ;;
  esac
}
timeout() {
  [[ $3 == nix-channel ]] || return 1
  ln -sfn "$root/staged" "$NIX_STATE_DIR/profiles/per-user/root/channels"
}
nix-env() {
  [[ $1 == --profile && $3 == --set ]] || return 1
  ln -sfn "$4" "$2"
}
export -f systemctl nixos-rebuild timeout nix-env

run() {
  : > "$root/actions"
  bash -euo pipefail "$root/update" "$@" > "$root/log" 2>&1
}
trap 'echo "Failed at line $LINENO: $BASH_COMMAND" >&2; cat "$root/log" "$root/actions" >&2' ERR
accept() { run "$@" <<< $'y\ny'; }
reject() {
  local reason=$1
  shift
  if accept "$@"; then echo "Expected rejection: $reason" >&2; return 1; fi
  grep -Fq "$reason" "$root/log" || { echo "Expected rejection: $reason" >&2; return 1; }
  test ! -s "$root/actions"
}
pin() { git -C "$repo" rev-parse --verify "refs/nixos/accepted/$1"; }
tag_id() { git -C "$root/$1" rev-parse --verify "refs/tags/$2"; }
release() { git -C "$root/$1" tag -s -m "Release $2" "$2" "${3:-HEAD}"; }
source_repo() {
  local name=$1
  ssh-keygen -q -t ed25519 -N '' -C test -f "$root/$name.key"
  printf '%s namespaces="git" %s\n' "$name" "$(<"$root/$name.key.pub")" > "$repo/$name.allowed_signers"
  chmod 600 "$repo/$name.allowed_signers"
  git init -q --initial-branch=main "$root/$name"
  git -C "$root/$name" config user.name Test
  git -C "$root/$name" config user.email test@example.org
  git -C "$root/$name" config gpg.format ssh
  git -C "$root/$name" config user.signingkey "$root/$name.key"
  git -C "$repo" remote add "$name" "$root/$name"
}

# Daily upgrades need neither Git enrolment nor a working remote.
run --all
test -f "$root/daily"
rm "$root/daily"
mkdir -p "$repo"
git init -q --bare "$repo"
source_repo platform
platform=$root/platform
mkdir "$platform/modules"
echo one > "$platform/modules/version"
echo unrelated > "$platform/configuration.nix"
git -C "$platform" add .
git -C "$platform" commit -qm first
first=$(git -C "$platform" rev-parse HEAD)
chmod 755 "$repo"
reject 'mode 700' --all
test -f "$root/daily"
chmod 700 "$repo"
reject 'missing trusted release'
reject 'no stable release' --enrol platform "$first"
release platform v1.0.0
initial=$(tag_id platform v1.0.0)
reject 'does not match' --enrol platform "$first"
chmod 644 "$repo/platform.allowed_signers"
reject 'mode 600' --enrol platform "$initial"
chmod 600 "$repo/platform.allowed_signers"
run --enrol platform "$initial"
test ! -s "$root/actions"
test ! -e "$live/modules"
reject 'reference already exists' --enrol platform "$initial"
echo "$first" > "$repo/shallow"
reject 'full bare repository'
rm "$repo/shallow"

# Commits and prereleases never become stable updates on their own.
echo two > "$platform/modules/version"
git -C "$platform" commit -qam development
git -C "$platform" tag v9.0.0-rc.1
git -C "$platform" tag v09.0.0
accept
test "$(<"$live/modules/version")" = one
test ! -s "$live/configuration.nix"
run
grep -Fq 'already up to date' "$root/log"
test ! -s "$root/actions"
ln -sfn "$root/old" "$profiles/system"
ln -sfn "$root/old" "$root/run/current-system"

# Never fall back to an earlier valid tag. Check the signed name and target type.
git -C "$platform" tag v1.1.0
reject 'trusted SSH tag signature'
git -C "$platform" tag -fa -m unsigned v1.1.0
reject 'trusted SSH tag signature'
git -C "$platform" update-ref refs/tags/v1.1.0 "$initial"
reject 'directly on a commit'
git -C "$platform" tag -d v1.1.0
release platform v1.1.0 v1.0.0
reject 'directly on a commit'
git -C "$platform" tag -d v1.1.0
release platform v1.9.0 "$first"
release platform v1.10.0
next=$(tag_id platform v1.10.0)

source_repo personal
personal=$root/personal
mkdir -p "$personal/home" "$personal/hosts/development"
echo original > "$personal/home/version"
touch "$personal/hosts/development/default.nix"
git -C "$personal" add .
git -C "$personal" commit -qm first
release personal v0.1.0
start=$(tag_id personal v0.1.0)
reject 'personal: missing trusted release'
mv "$repo/personal.allowed_signers" "$root/signers"
reject 'personal.allowed_signers' --enrol personal "$start"
ln -s "$root/signers" "$repo/personal.allowed_signers"
reject 'personal.allowed_signers' --enrol personal "$start"
mv -T "$root/signers" "$repo/personal.allowed_signers"
run --enrol personal "$start"
echo reviewed > "$personal/home/version"
git -C "$personal" commit -qam second
git -C "$personal" -c user.signingkey="$root/platform.key" tag -s -m wrong v0.2.0
reject 'personal: v0.2.0 requires a trusted SSH tag signature'
git -C "$personal" tag -d v0.2.0

# Git signs the release through an agent with only the public key on disk.
ssh-agent -a "$root/agent" bash -eu <<'BASH'
  ssh-add -q "$root/personal.key"
  rm "$root/personal.key"
  git -C "$root/personal" -c user.signingkey="$root/personal.key.pub" tag -s -m approved v0.2.0
BASH
approved=$(tag_id personal v0.2.0)
run <<< n
test ! -s "$root/actions"
run <<< $'y\nn'
grep -qx 'test old' "$root/actions"
for step in build test switch; do
  if fault=$step accept; then exit 1; fi
  grep -q "^$step " "$root/actions"
  test "$root/run/current-system" -ef "$root/old"
  test "$profiles/system" -ef "$root/old"
  test "$(<"$live/modules/version")" = one
  test "$(pin platform)" = "$initial"
  test "$(pin personal)" = "$start"
done

# A failed compare-and-swap must restore both sources, the system and desktop channels.
touch "$repo/refs/nixos/accepted/personal.lock"
if DESKTOP_MODULES=true accept --all; then exit 1; fi
grep -qx 'switch old' "$root/actions"
test "$profiles/per-user/root/channels" -ef "$root/channels"
test "$(<"$live/modules/version")" = one
test ! -e "$live/personal/home"
test "$(pin platform)" = "$initial"
test "$(pin personal)" = "$start"
rm "$repo/refs/nixos/accepted/personal.lock"
accept
test "$(<"$live/modules/version")" = two
test "$(<"$live/personal/home/version")" = reviewed
test "$(pin platform)" = "$next"
test "$(pin personal)" = "$approved"
run
test ! -s "$root/actions"

git -C "$personal" tag -d v0.2.0
reject 'personal: refusing an older or replaced release'
git -C "$personal" update-ref refs/tags/v0.2.0 "$approved"
git -C "$platform" tag -d v1.10.0
reject 'platform: refusing an older or replaced release'
release platform v1.10.0 "$first"
reject 'platform: refusing an older or replaced release'
release platform v2.0.0 "$first"
reject 'does not descend'
unrelated=$(git -C "$platform" commit-tree 'HEAD^{tree}' -m unrelated)
release platform v2.0.1 "$unrelated"
reject 'does not descend'
test "$(pin platform)" = "$next"
test "$(pin personal)" = "$approved"

# Rotate a key without changing the managed files. A declined release must
# leave the old minimum intact; an accepted one must still advance it.
ssh-keygen -q -t ed25519 -N '' -C rotation -f "$root/replacement"
git -C "$platform" -c user.signingkey="$root/replacement" tag -s -m rotation v2.1.0
reject 'trusted SSH tag signature'
printf 'platform namespaces="git" %s\n' "$(<"$root/replacement.pub")" >> "$repo/platform.allowed_signers"
run <<< n
grep -Fq 'no changes to managed files' "$root/log"
test "$(pin platform)" = "$next"
accept
test "$(pin platform)" = "$(tag_id platform v2.1.0)"
test "$(pin personal)" = "$approved"
touch "$out"
