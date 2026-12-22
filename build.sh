#!/usr/bin/env bash
# Builds the 32-bit proxy xinput1_3.dll.
#   bash build.sh                       full modern-controls DLL (version "dev")
#   bash build.sh --quick-pickup        standalone Quick Pickup DLL
#   bash build.sh --all                 both DLLs
#   VERSION=0.1.0 bash build.sh package both release zips
# Toolchain: CXX32/CC32 if set (CI uses MinGW-w64), otherwise zig, otherwise i686-w64-mingw32-g++.
# zig comes from PATH, or set ZIG, e.g. ZIG="uv tool run --from ziglang==0.17.0 python -m ziglang".
set -euo pipefail
cd "$(dirname "$0")"
ZIG="${ZIG:-zig}"
VERSION="${VERSION:-dev}"
WARNFLAGS="${WARNFLAGS:--Wall -Wextra -Werror}"
mkdir -p build build/quick-pickup

mode=full
do_package=0
for arg in "$@"; do
  case "$arg" in
    --quick-pickup) mode=quick-pickup ;;
    --all) mode=all ;;
    package) do_package=1; mode=all ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

have_zig() { command -v "${ZIG%% *}" >/dev/null 2>&1 || [ -x "$ZIG" ]; }
if [ -n "${CXX32:-}" ]; then
  TOOLCHAIN=mingw
  CC32="${CC32:-${CXX32%g++}gcc}"
elif have_zig; then
  TOOLCHAIN=zig
elif command -v i686-w64-mingw32-g++ >/dev/null 2>&1; then
  TOOLCHAIN=mingw
  CXX32=i686-w64-mingw32-g++
  CC32=i686-w64-mingw32-gcc
else
  echo "Need zig or i686-w64-mingw32-g++ to build." >&2
  exit 1
fi

embed_ini() {  # embed_ini src.ini dest.h
  python3 - "$1" "$2" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
lines = open(src, encoding="utf-8").read().splitlines()
body = "".join('    "' + l.replace("\\", "\\\\").replace('"', '\\"') + '\\r\\n"\n' for l in lines)
open(dst, "w").write("static const char kDefaultIni[] =\n" + body + "    ;\n")
PY
}

# assets/icons/*.png -> build/icons_data.h (kEmbeddedIcons, ARGB pixels): the pickup log's built-in item pictures.
python3 - <<'PY'
import glob, os, struct, zlib
def rgba(path):  # 8-bit RGBA, non-interlaced (as the icons are saved)
    d = open(path, "rb").read()
    assert d[:8] == b"\x89PNG\r\n\x1a\n", path
    i, idat = 8, b""
    while i < len(d):
        n, t = struct.unpack(">I4s", d[i:i + 8])
        c = d[i + 8:i + 8 + n]
        if t == b"IHDR":
            w, h, depth, ctype, _, _, lace = struct.unpack(">IIBBBBB", c)
            assert depth == 8 and ctype == 6 and lace == 0, path
        elif t == b"IDAT":
            idat += c
        i += 12 + n
    raw, stride, out, prev = zlib.decompress(idat), w * 4, [], bytearray(w * 4)
    for y in range(h):
        f, line = raw[y * (stride + 1)], bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for x in range(stride):
            a = line[x - 4] if x >= 4 else 0
            b, c = prev[x], prev[x - 4] if x >= 4 else 0
            if f == 1: line[x] = (line[x] + a) & 255
            elif f == 2: line[x] = (line[x] + b) & 255
            elif f == 3: line[x] = (line[x] + (a + b) // 2) & 255
            elif f == 4:
                pa, pb, pc = abs(b - c), abs(a - c), abs(a + b - 2 * c)
                line[x] = (line[x] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        out += [line[x + 3] << 24 | line[x] << 16 | line[x + 1] << 8 | line[x + 2] for x in range(0, stride, 4)]
        prev = line
    return w, h, out
src, table = "", ""
for k, path in enumerate(sorted(glob.glob("assets/icons/*.png"))):
    w, h, px = rgba(path)
    src += f"static const uint32_t kIconPx{k}[] = {{" + ",".join(f"0x{p:X}" for p in px) + "};\n"
    table += f'    {{"{os.path.basename(path)[:-4]}", {w}, {h}, kIconPx{k}}},\n'
open("build/icons_data.h", "w").write(src + "static const EmbeddedIcon kEmbeddedIcons[] = {\n" + table + "};\n")
PY

MH=third_party/minhook/src
compile_c() {  # compile_c src dest
  if [ "$TOOLCHAIN" = zig ]; then
    $ZIG cc -target x86-windows-gnu -O2 -c "$1" -o "$2" -Ithird_party/minhook/include
  else
    $CC32 -O2 -c "$1" -o "$2" -Ithird_party/minhook/include
  fi
}
for f in hook buffer trampoline hde/hde32; do
  compile_c $MH/$f.c build/mh_$(basename $f).o
done

compile_dll() {  # compile_dll out.dll extra_defines... -- sources...
  local out="$1"; shift
  local defs=() srcs=()
  local seen_sep=0
  for a in "$@"; do
    if [ "$a" = -- ]; then seen_sep=1; continue; fi
    if [ $seen_sep = 0 ]; then defs+=("$a"); else srcs+=("$a"); fi
  done
  if [ "$TOOLCHAIN" = zig ]; then
    $ZIG c++ -target x86-windows-gnu -O2 -std=c++17 -shared -fno-exceptions -fno-rtti -g0 -s \
      $WARNFLAGS "-DRE4MC_VERSION_STR=\"$VERSION\"" "${defs[@]}" \
      -Ithird_party/minhook/include -Isrc -Ibuild "${srcs[@]}" build/mh_*.o src/xinput1_3.def \
      -o "$out" -luser32 -lkernel32 -lgdi32
  else
    $CXX32 -O2 -std=c++17 -shared -fno-exceptions -fno-rtti -g0 -s -static-libgcc -static-libstdc++ \
      $WARNFLAGS "-DRE4MC_VERSION_STR=\"$VERSION\"" "${defs[@]}" \
      -Ithird_party/minhook/include -Isrc -Ibuild "${srcs[@]}" build/mh_*.o src/xinput1_3.def \
      -o "$out" -luser32 -lkernel32 -lgdi32
  fi
}

FULL_SRCS=(src/*.cpp)
QP_SRCS=(src/main.cpp src/config.cpp src/pickup.cpp src/ticker.cpp src/xinput_proxy.cpp src/game.cpp src/crosshair.cpp)

if [ "$mode" = full ] || [ "$mode" = all ]; then
  embed_ini src/default.ini build/default_ini.h
  compile_dll build/xinput1_3.dll -- "${FULL_SRCS[@]}"
  ls -la build/xinput1_3.dll
fi

if [ "$mode" = quick-pickup ] || [ "$mode" = all ]; then
  embed_ini src/quick_pickup.ini build/quick-pickup/default_ini.h
  # Standalone looks for default_ini.h on the include path; put that directory first.
  if [ "$TOOLCHAIN" = zig ]; then
    $ZIG c++ -target x86-windows-gnu -O2 -std=c++17 -shared -fno-exceptions -fno-rtti -g0 -s \
      $WARNFLAGS "-DRE4MC_VERSION_STR=\"$VERSION\"" -DQUICK_PICKUP_ONLY \
      -Ithird_party/minhook/include -Isrc -Ibuild/quick-pickup -Ibuild "${QP_SRCS[@]}" build/mh_*.o src/xinput1_3.def \
      -o build/quick-pickup/xinput1_3.dll -luser32 -lkernel32 -lgdi32
  else
    $CXX32 -O2 -std=c++17 -shared -fno-exceptions -fno-rtti -g0 -s -static-libgcc -static-libstdc++ \
      $WARNFLAGS "-DRE4MC_VERSION_STR=\"$VERSION\"" -DQUICK_PICKUP_ONLY \
      -Ithird_party/minhook/include -Isrc -Ibuild/quick-pickup -Ibuild "${QP_SRCS[@]}" build/mh_*.o src/xinput1_3.def \
      -o build/quick-pickup/xinput1_3.dll -luser32 -lkernel32 -lgdi32
  fi
  ls -la build/quick-pickup/xinput1_3.dll
fi

if [ "$do_package" = 1 ]; then
  mkdir -p dist
  python3 - "$VERSION" <<'PY'
import sys, zipfile
v = sys.argv[1]

def add(z, src, dst, root, executable=False):
    info = zipfile.ZipInfo.from_file(src, root + dst)
    info.compress_type = zipfile.ZIP_DEFLATED
    info.external_attr = (0o100755 if executable else 0o100644) << 16
    with open(src, "rb") as f:
        z.writestr(info, f.read())

full_root = f"RE4ModernControls-v{v}/"
full_out = f"dist/RE4ModernControls-v{v}.zip"
with zipfile.ZipFile(full_out, "w") as z:
    add(z, "installer/install.bat", "install.bat", full_root)
    add(z, "installer/install.ps1", "install.ps1", full_root)
    add(z, "installer/install.sh", "install.sh", full_root, executable=True)
    add(z, "docs/INSTALL.txt", "README.txt", full_root)
    add(z, "LICENSE", "LICENSE.txt", full_root)
    add(z, "build/xinput1_3.dll", "files/xinput1_3.dll", full_root)
    add(z, "src/default.ini", "files/default.ini", full_root)
print(full_out)

qp_root = f"re4uhd-quick-pickup-v{v}/"
qp_out = f"dist/re4uhd-quick-pickup-v{v}.zip"
with zipfile.ZipFile(qp_out, "w") as z:
    add(z, "installer/quick-pickup/install.bat", "install.bat", qp_root)
    add(z, "installer/quick-pickup/install.ps1", "install.ps1", qp_root)
    add(z, "installer/quick-pickup/install.sh", "install.sh", qp_root, executable=True)
    add(z, "docs/INSTALL-QUICK-PICKUP.txt", "README.txt", qp_root)
    add(z, "LICENSE", "LICENSE.txt", qp_root)
    add(z, "build/quick-pickup/xinput1_3.dll", "files/xinput1_3.dll", qp_root)
    add(z, "src/quick_pickup.ini", "files/default.ini", qp_root)
print(qp_out)
PY
fi
