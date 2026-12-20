#!/bin/bash
# Runs inside the MozillaBuild shell on a GitHub Windows runner, see windows.yml.
#
# Drives the project's own build-one-off.sh, which is left untouched: CI-only
# settings go into a separate mozconfig selected through $MOZCONFIG, which takes
# precedence over the mozconfig build-one-off.sh copies into the source tree.

ROOT="$(pwd)"   # build root, set through start-shell.bat -where
VER="${1:?version, e.g. 153}"

log() { echo; echo "[ci $(date '+%H:%M:%S')] $*"; }

log "build root: $ROOT  version: $VER  jobs: $JOBS"

# CI mozconfig: the project's Windows mozconfig plus CI-only additions.
# A later MOZ_MAKE_FLAGS replaces the earlier one, so this overrides the -j16
# that is sized for the maintainers' hardware.
{
  cat "$ROOT/thunderbird-patches/$VER/mozconfig"
  echo
  echo "# CI-only additions, see .github/workflows/windows-build.sh"
  echo "mk_add_options MOZ_MAKE_FLAGS=\"$JOBS\""
  # The mozconfig hard-codes the MSVC redistributables at the path they have on the
  # maintainers' build machine, and configure rejects any other as "Invalid Win32 Redist
  # directory". --with-redist makes configure take them, for whichever CPU is being
  # targeted, from the Visual Studio that mach bootstrap installs.
  echo "export WIN32_REDIST_DIR="
  echo "ac_add_options --with-redist"
} > "$ROOT/mozconfig-ci"
log "mozconfig ($MOZCONFIG):"
cat "$ROOT/mozconfig-ci"

log "disk before:"
df -h /d | tail -1

# Resource sampler; its output is uploaded with the build results.
(
  while true; do
    echo "$(date '+%H:%M:%S')  $(awk '/MemTotal/ {t=$2} /MemAvailable/ {a=$2} END {printf "RAM in use %5d of %d MB", (t-a)/1024, t/1024}' /proc/meminfo)  |  $(df -k /d | awk 'NR==2 {printf "D: used %d GB, free %d GB", $3/1048576, $4/1048576}')"
    sleep 60
  done
) > "$ROOT/resources.log" 2>&1 &
SAMPLER=$!
trap 'kill $SAMPLER 2>/dev/null' EXIT

start=$(date +%s)
./build-one-off.sh "$VER" < /dev/null
status=$?

log "build-one-off.sh exited with status $status after $(( ($(date +%s) - start) / 60 )) minutes"
log "disk after:"
df -h /d | tail -1
exit $status
