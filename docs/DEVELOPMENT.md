# Development

## How it works

The game imports `XINPUT1_3.dll`. The mod is a proxy with that name placed next to `bio4.exe`: it forwards every
XInput call to the system XInput, rewrites pad 0 before the game sees it, and hooks the game's camera and input code
with [MinHook](https://github.com/TsudaKageyu/minhook). `bio4.exe` is built with ASLR, so all game addresses are
stored relative to the image base (`src/re4.h`), and every hook checks the expected code bytes before it patches
anything. It runs side by side with re4_tweaks, which loads through `dinput8.dll`.

Code map:

| File | What |
|---|---|
| `src/xinput_proxy.cpp` | XInput forwarding, import-slot redirection |
| `src/camera.cpp` | free camera, camera-relative movement, run mode, walk while aiming |
| `src/config.cpp` | `RE4ModernControls.ini`: defaults, live reload |
| `src/game.cpp` | hook setup, the `CameraControl::move` probe that logs camera mode / Leon's state |
| `src/re4.h` | addresses and struct offsets for this `bio4.exe` build |
| `src/crosshair.cpp` | laser end point -> screen, D3D9 `Present` hook drawing the reticle |
| `src/default.ini` | the settings file template: embedded into the DLL by `build.sh` and shipped to the installers |
| `installer/` | `install.sh` (Linux/Deck: Steam library search, Proton `AppDefaults\bio4.exe\DllOverrides` in the prefix's `user.reg`), `install.ps1` + `install.bat` (Windows) |

Reverse-engineering notes, addresses and the milestone plan: [RE-NOTES.md](RE-NOTES.md).

## Building

Requires [zig](https://ziglang.org/) or MinGW-w64 (`i686-w64-mingw32-g++`, what the CI workflow uses), bash and
python3.

```sh
bash build.sh                                                         # zig on PATH -> build/xinput1_3.dll
bash build.sh --quick-pickup                                          # standalone Quick Pickup -> build/quick-pickup/xinput1_3.dll
bash build.sh --all                                                   # both DLLs
ZIG="uv tool run --from ziglang==0.17.0 python -m ziglang" bash build.sh  # zig from PyPI via uv
CXX32=i686-w64-mingw32-g++ bash build.sh --all                        # MinGW-w64, as CI does
VERSION=0.1.0 bash build.sh package                                   # + dist/RE4ModernControls-v0.1.0.zip
                                                                      #   and dist/re4uhd-quick-pickup-v0.1.0.zip
g++ -std=c++17 -Wall -Wextra -Werror -Isrc tests/host_tests.cpp -o build/host_tests && build/host_tests
```

The standalone Quick Pickup build defines `QUICK_PICKUP_ONLY`. It still ships as `xinput1_3.dll` (the game loads that
name), but it only installs the pickup hooks, the pickup ticker's Present hook, the XInput proxy and the config
loader. Tank controls, camera, aiming, QTEs and weapons stay original.

## Releasing

Push a tag `vX.Y.Z`. The workflow builds both DLLs with that version and packages `RE4ModernControls-vX.Y.Z.zip`
(installers, `files/xinput1_3.dll`, `files/default.ini`, README, licence) and `re4uhd-quick-pickup-vX.Y.Z.zip`
(standalone Quick Pickup). Before publishing it tests the Linux installer against a fake Steam library, the Windows
installer on a Windows runner, and loads the DLL into a 32-bit Windows process to check it starts and stays inactive
outside RE4. Only then is the GitHub release created.
Every push to `main` runs the same build and tests and uploads the zips as a workflow artifact. Pull requests and
pushes to `main` also run `.github/workflows/ci.yml` (MinGW-w64 builds of both DLLs, host unit tests, script syntax).

## Log

`Bin32/RE4ModernControls.log` (rewritten on every start): load and hook results, config, and one line whenever the
camera mode, Leon's routine bytes or the aim keys change.

## Testing in the running game

Two files in `Bin32` drive and read the game while it runs, for tests without a controller or a debugger:

- **Scripted pad:** `RE4MC_input.txt`, one step per line: `<ms> <lx> <ly> <rx> <ry> <buttons hex> <lt> <rt>` (sticks
  -1..1, triggers 0..255). It replaces the physical pad until the last step ends, and is deleted once read.
- **Test kit:** write commands to another name, then rename it to `RE4MC_cmd.txt`. The mod takes it (renamed to
  `RE4MC_cmd.done`), runs it and writes `RE4MC_cmd-out.txt`, ending with `done <n> ok <n> errors`. Commands:
  `status` (Leon, Ashley, the game camera, the mod's camera and fade, the held keys), `peek <va> [bytes]`,
  `f32 <va> [count]`, `u32 <va> [count]`, `ptr <va> <offset>...` (addresses in hex as Ghidra shows them) and
  `log <text>`. Details in `src/testkit.cpp`.
