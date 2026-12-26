# shellcheck shell=bash
# Run the merged service hooks in a Nix build directory with local responses.
set -euo pipefail
: "${preStart:?}" "${postStart:?}" "${postStop:?}" "${checkAge:?}" "${out:?}"
export STATE_DIRECTORY="$PWD/state"
mkdir "$STATE_DIRECTORY"
touch "$STATE_DIRECTORY/config.lock"
export PATH="$PWD:$PATH"
echo "#!$SHELL" > nix-channel
cat >> nix-channel <<'EOF'
case "$*" in
  --list) echo "nixos https://channels.example.test/stable" ;;
  "--update nixos --option tarball-ttl 0")
    if [[ $fault == stall ]]; then exec sleep 3; fi
    [[ $fault != offline ]] ;;
  *) touch unexpected-channel-command; exit 2 ;;
esac
EOF
chmod +x nix-channel
# Keep GNU timeout's kill-after policy, but shorten the transfer deadline.
timeout() { command timeout "$1" 0.2s "${@:3}"; }
nix-instantiate() { echo "$PWD"; }
curl() {
  [[ ${!#} == https://channels.example.test/stable/git-revision ]] || return 1
  case $fault in
    unavailable) return 7 ;;
    mismatch) printf '%040d\n' 2 ;;
    *) cat .git-revision ;;
  esac
}
export -f timeout nix-instantiate curl
printf '%040d\n' 1 > .git-revision

export fault
for fault in offline stall unavailable mismatch; do
  status=0
  bash -e -c "$preStart" || status=$?
  if [[ $status == 0 ]]; then
    echo "Accepted an unverified NixOS release: $fault" >&2
    exit 1
  fi
  if [[ $fault == stall ]]; then test "$status" = 124; fi
done

# A transient failure clears silently when the retry succeeds.
touch "$STATE_DIRECTORY/watchdog"
SERVICE_RESULT=exit-code bash -e -c "$postStop"
test -e "$STATE_DIRECTORY/first-failure"
touch -d '45 minutes ago' "$STATE_DIRECTORY/first-failure"
bash -e -c "$checkAge"
test ! -e "$STATE_DIRECTORY/failed"
bash -e -c "$postStart"
SERVICE_RESULT=success bash -e -c "$postStop"
test ! -e "$STATE_DIRECTORY/first-failure"

# Repeated failures, including slow ones, must not restart the grace period.
SERVICE_RESULT=timeout bash -e -c "$postStop"
touch -d '61 minutes ago' "$STATE_DIRECTORY/first-failure"
SERVICE_RESULT=exit-code bash -e -c "$postStop"
bash -e -c "$checkAge"
test -e "$STATE_DIRECTORY/failed"
SERVICE_RESULT=exit-code bash -e -c "$postStop"
test ! -e "$STATE_DIRECTORY/first-failure"
test ! -e "$STATE_DIRECTORY/overdue"

# Recovery contacts only the official channel, even on workstations.
fault=online bash -e -c "$preStart"
test ! -e unexpected-channel-command
bash -e -c "$postStart"
test ! -e "$STATE_DIRECTORY/failed"

# The watchdog still works if the update service never runs.
touch -d '49 hours ago' "$STATE_DIRECTORY/watchdog"
bash -e -c "$checkAge"
test -e "$STATE_DIRECTORY/overdue"
bash -e -c "$postStart"
bash -e -c "$checkAge"
test ! -e "$STATE_DIRECTORY/overdue"
touch "$out"
