#!/bin/bash
# Runs inside the MozillaBuild shell on a GitHub Windows runner, see windows.yml.
#
# Drives the project's own build-one-off.sh. CI-only settings go into a separate
# mozconfig selected through $MOZCONFIG, which takes precedence over the mozconfig
# build-one-off.sh copies into the source tree.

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
  echo "unset WIN32_REDIST_DIR"
  echo "ac_add_options --with-redist"
} > "$ROOT/mozconfig-ci"
log "mozconfig ($MOZCONFIG):"
cat "$ROOT/mozconfig-ci"

log "disk before:"
df -h /d | tail -1

# bootstrap downloads the Visual Studio packages without any timeout, so one stalled
# connection waits forever. A default socket timeout turns a stall into an error, which
# the download code retries. Python picks the setting up through sitecustomize.
mkdir -p "$ROOT/pytimeouts"
echo "import socket" > "$ROOT/pytimeouts/sitecustomize.py"
echo "socket.setdefaulttimeout(60)" >> "$ROOT/pytimeouts/sitecustomize.py"
export PYTHONPATH="$(cygpath -w "$ROOT/pytimeouts")${PYTHONPATH:+;$PYTHONPATH}"
# Let output reach the build log as soon as it is printed; the watchdog below watches it.
export PYTHONUNBUFFERED=1
log "default socket timeout seen by Python: $(python -c 'import socket; print(socket.getdefaulttimeout())' 2>&1)"

# Resource sampler; its output is uploaded with the build results.
SAMPLER_PS1="$(cygpath -w "$ROOT/thunderbird-patches/.github/workflows/windows-sample.ps1")"
(
  while true; do
    echo "$(date '+%H:%M:%S')  $(/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$SAMPLER_PS1" | tail -1)  |  $(df -k /d | awk 'NR==2 {printf "D: used %d GB, free %d GB", $3/1048576, $4/1048576}')"
    sleep 60
  done
) > "$ROOT/resources.log" 2>&1 &
SAMPLER=$!
trap 'kill $SAMPLER 2>/dev/null' EXIT

# The build writes to a log file, which is echoed into the step log as it grows.
# A watchdog stops the build if the log stops growing: a build that hangs rather than
# fails, as a stalled download does, would otherwise sit there until the job's time limit.
SILENCE_LIMIT=$((45 * 60))
start=$(date +%s)
./build-one-off.sh "$VER" < /dev/null > "$ROOT/build.log" 2>&1 &
BUILD=$!
BUILD_WINPID=$(cat "/proc/$BUILD/winpid" 2>/dev/null)
tail -f "$ROOT/build.log" &
FOLLOWER=$!
(
  last_size=0
  last_growth=$(date +%s)
  while kill -0 "$BUILD" 2>/dev/null; do
    sleep 60
    size=$(stat -c %s "$ROOT/build.log" 2>/dev/null || echo 0)
    if [ "$size" != "$last_size" ]; then
      last_size=$size
      last_growth=$(date +%s)
    elif [ $(( $(date +%s) - last_growth )) -gt "$SILENCE_LIMIT" ]; then
      log "nothing written to the build log for $((SILENCE_LIMIT / 60)) minutes, stopping the build"
      touch "$ROOT/silence"
      # Take the whole process tree down, mach and the compilers included.
      [ -n "$BUILD_WINPID" ] && /c/Windows/System32/taskkill.exe -F -T -PID "$BUILD_WINPID" > /dev/null 2>&1
      kill "$BUILD" 2>/dev/null
    fi
  done
) &
WATCHDOG=$!
wait "$BUILD"
status=$?
kill "$WATCHDOG" "$FOLLOWER" 2>/dev/null
wait "$WATCHDOG" 2>/dev/null
[ -f "$ROOT/silence" ] && status=124

log "build-one-off.sh exited with status $status after $(( ($(date +%s) - start) / 60 )) minutes"
log "lowest free RAM seen: $(awk '{ s = $2; gsub(/,/, "", s) } s ~ /^[0-9]+$/ { if (min == "" || s + 0 < min) min = s + 0 } END { print (min == "" ? "no samples" : min " MB") }' "$ROOT/resources.log")"
log "disk after:"
df -h /d | tail -1
exit $status
