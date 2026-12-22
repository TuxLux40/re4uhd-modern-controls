#!/usr/bin/env bash
# RE4 Quick Pickup installer for Linux and Steam Deck (Proton).
#   ./install.sh               install or update
#   ./install.sh --uninstall   remove the mod
#   ./install.sh --game-dir "/path/to/Resident Evil 4"   use this game folder instead of searching Steam
set -euo pipefail

APPID=254700
SUPPORTED_SHA256=19aed4af0ab06a748ff8744d45ac5580fcd6be6b6b7e944b1ab8822a00c8ee4a
HERE="$(cd "$(dirname "$0")" && pwd)"
DLL_SRC="$HERE/files/xinput1_3.dll"
INI_TEMPLATE="$HERE/files/default.ini"
REG_SECTION='[Software\\Wine\\AppDefaults\\bio4.exe\\DllOverrides]'
REG_MATCH='AppDefaults\\bio4.exe\\DllOverrides]'

mode=install
game_dir=""
while [ $# -gt 0 ]; do
  case "$1" in
    --uninstall) mode=uninstall ;;
    --defaults) ;;
    --game-dir) game_dir="${2:-}"; shift ;;
    -h|--help) sed -n '2,6p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1"; exit 1 ;;
  esac
  shift
done

say() { printf '%s\n' "$*"; }
die() { printf '\nError: %s\n' "$*" >&2; exit 1; }

steam_roots=()
for r in "$HOME/.local/share/Steam" "$HOME/.steam/steam" "$HOME/.steam/root" \
         "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam" "$HOME/snap/steam/common/.local/share/Steam"; do
  [ -f "$r/steamapps/libraryfolders.vdf" ] && steam_roots+=("$(cd "$r" && pwd -P)")
done

libraries=()
for r in "${steam_roots[@]}"; do
  libraries+=("$r")
  while IFS= read -r p; do libraries+=("$p"); done < <(
    sed -n 's/^[[:space:]]*"path"[[:space:]]*"\(.*\)"[[:space:]]*$/\1/p' "$r/steamapps/libraryfolders.vdf")
done

if [ -z "$game_dir" ]; then
  for lib in "${libraries[@]}"; do
    acf="$lib/steamapps/appmanifest_$APPID.acf"
    [ -f "$acf" ] || continue
    name=$(sed -n 's/^[[:space:]]*"installdir"[[:space:]]*"\(.*\)"[[:space:]]*$/\1/p' "$acf")
    [ -f "$lib/steamapps/common/$name/Bin32/bio4.exe" ] && { game_dir="$lib/steamapps/common/$name"; break; }
  done
fi
[ -n "$game_dir" ] || die "Resident Evil 4 (2005) was not found in your Steam libraries.
Run the installer again with: ./install.sh --game-dir \"/path/to/Resident Evil 4\""
bin="$game_dir/Bin32"
[ -f "$bin/bio4.exe" ] || die "$bin/bio4.exe not found. Is this the Resident Evil 4 folder?"

prefix_reg=""
for lib in "${libraries[@]}"; do
  [ -f "$lib/steamapps/compatdata/$APPID/pfx/user.reg" ] && { prefix_reg="$lib/steamapps/compatdata/$APPID/pfx/user.reg"; break; }
done

if ps -eo comm= | grep -qx bio4.exe; then die "Resident Evil 4 is running. Quit the game first."; fi

say "RE4 Quick Pickup"
say "Game folder: $game_dir"

reg_add() {
  [ -n "$prefix_reg" ] || return 1
  grep -qF "$REG_MATCH" "$prefix_reg" && return 0
  cp "$prefix_reg" "$prefix_reg.re4qp-backup"
  printf '\n%s %s\n"xinput1_3"="native,builtin"\n' "$REG_SECTION" "$(date +%s)" >> "$prefix_reg"
}
reg_remove() {
  [ -n "$prefix_reg" ] || return 0
  grep -qF "$REG_MATCH" "$prefix_reg" || return 0
  REG_MATCH="$REG_MATCH" awk 'BEGIN {m = ENVIRON["REG_MATCH"]} substr($0, 1, 1) == "[" && index($0, m) {skip=1; next}
       skip && /^$/ {skip=0; next}
       !skip' "$prefix_reg" > "$prefix_reg.tmp" && mv "$prefix_reg.tmp" "$prefix_reg"
}

is_ours() { [ -f "$1" ] && grep -qa "RE4 Quick Pickup" "$1"; }

if [ "$mode" = uninstall ]; then
  if is_ours "$bin/xinput1_3.dll"; then rm -f "$bin/xinput1_3.dll"; say "Removed Quick Pickup."; else say "Quick Pickup is not installed."; fi
  [ -f "$bin/xinput1_3.dll.re4qp-backup" ] && mv "$bin/xinput1_3.dll.re4qp-backup" "$bin/xinput1_3.dll" && say "Restored your previous xinput1_3.dll."
  rm -f "$bin/RE4QuickPickup.ini" "$bin/RE4QuickPickup.log"
  reg_remove
  say "Done. If you added a WINEDLLOVERRIDES launch option for this mod yourself, you can remove it now."
  exit 0
fi

[ -f "$DLL_SRC" ] || die "files/xinput1_3.dll is missing next to this script. Extract the whole zip first."
if command -v sha256sum >/dev/null; then
  sum=$(sha256sum "$bin/bio4.exe" | cut -d' ' -f1)
  if [ "$sum" != "$SUPPORTED_SHA256" ]; then
    say ""
    say "Warning: this bio4.exe is not the version the mod supports (Steam, update 1.1.0)."
    say "The mod will load but stay inactive, and the game plays as usual."
  fi
fi

if [ -f "$bin/xinput1_3.dll" ] && ! is_ours "$bin/xinput1_3.dll"; then
  mv "$bin/xinput1_3.dll" "$bin/xinput1_3.dll.re4qp-backup"
  say "Kept your previous xinput1_3.dll as xinput1_3.dll.re4qp-backup."
fi
cp "$DLL_SRC" "$bin/xinput1_3.dll.new" && mv "$bin/xinput1_3.dll.new" "$bin/xinput1_3.dll"
say "Installed Quick Pickup."

ini="$bin/RE4QuickPickup.ini"
if [ ! -f "$ini" ]; then
  tr -d '\r' < "$INI_TEMPLATE" | sed 's/$/\r/' > "$ini"
  say "Wrote $ini"
fi

say ""
if reg_add; then
  say "Proton is set up to load the mod. Start Resident Evil 4 from Steam as usual."
else
  say "One more step, needed once: Resident Evil 4 has not been started on this PC yet."
  say "Either start the game once from Steam, quit it, and run this installer again,"
  say "or open Steam > Resident Evil 4 > Properties > Launch Options and paste:"
  say ""
  say '    WINEDLLOVERRIDES="xinput1_3=n,b" %command%'
fi
