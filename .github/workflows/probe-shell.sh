#!/bin/bash
# Runs inside the MozillaBuild shell on a GitHub Windows runner, see probe-windows.yml.

echo "== shell =="
uname -a
echo "HOME=$HOME"
echo "MOZILLABUILD=${MOZILLABUILD:-<unset>}"
echo "MSYSTEM=${MSYSTEM:-<unset>}  MSYS2_PATH_TYPE=${MSYS2_PATH_TYPE:-<unset>}"
echo "MOZ_WINDOWS_BOOTSTRAP=${MOZ_WINDOWS_BOOTSTRAP:-<unset>}"
echo
echo "== tools =="
for t in bash sh git hg python python3 pip3 uv wget curl tar sed patch diff make mozmake clang-cl cl rustc cargo rustup node nasm cbindgen pacman 7z; do
  printf '  %-10s %s\n' "$t" "$(command -v "$t" 2>/dev/null || echo '(not on PATH)')"
done
echo
echo "== versions =="
git --version | head -1
hg version 2>/dev/null | head -1
python --version
wget --version 2>/dev/null | head -1
tar --version 2>/dev/null | head -1
sed --version 2>/dev/null | head -1
bash --version | head -1
echo
echo "== python =="
python -c 'import platform, sys; print("  executable:", sys.executable); print("  arch:", platform.machine(), " version:", sys.version.split()[0])'
echo
echo "== GNU features the build scripts rely on =="
printf 'a\0b' | sed -z 's/a\0b/sed -z: ok\n/'
echo
echo "== pacman =="
echo "  packages installed: $(pacman -Q 2>/dev/null | wc -l)"
echo
echo "== line endings of checked-out files (CR counts must be 0) =="
for f in build/build-one-off.sh 153/mozconfig 153/series 153/branding/04-branding.patch .github/workflows/probe-shell.sh; do
  printf '  %-45s %s CR\n' "$f" "$(tr -cd '\r' < "$f" | wc -c)"
done
echo
echo "== disk =="
df -h /c /d 2>/dev/null
echo
echo "== end of probe =="
