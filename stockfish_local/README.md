# stockfish (vendored)

A patched local copy of the `stockfish` 1.8.1 Flutter package, used through
`dependency_overrides` in the app's `pubspec.yaml`. It wraps the Stockfish 18
engine (C++) behind Dart FFI. The app talks to it only through
`lib/engine/engine_manager.dart`.

## Layout

| Path | What |
|---|---|
| `lib/src/` | `Stockfish` class, FFI bindings, state |
| `ios/Stockfish/src/` | The engine sources, shared by every platform (kept under `ios/` for historical reasons) |
| `ios/FlutterStockfish/ffi.cpp` | The FFI bridge: pipes the engine's stdin/stdout to Dart |
| `android/`, `linux/`, `windows/` | Per-platform builds (CMake) |
| `macos/stockfish_pod/` (in the app) | The macOS pod; syncs its sources from `ios/` on every `pod install` |

## How it runs

- `stockfish_init()` creates two pipes; `stockfish_main()` dup2's them onto
  fds 0/1 and runs the UCI loop on its own isolate. Output lines come back
  through `stockfish_stdout_read()`, which returns NULL at EOF or after the
  `quitok` marker.
- Windows: the blocking loop runs on a detached native thread
  (`stockfish_main_start_async`) and stdout is polled without blocking
  (`stockfish_stdout_read_poll`); a blocking first call hung app startup.
- `stockfish_close_stdin_write_end()` ends the engine with EOF even when
  `quit` cannot be sent.

## Rules

- **The entry point is `stockfish_engine_main`, never `main`.** On Linux the
  engine is a shared library loaded into the app's process, and ELF binds an
  unresolved `main` to the executable's own `main()` first, so the engine would
  silently never start (confirmed with `LD_DEBUG=bindings`). The name is the
  same on every platform; `tool/release/build_linux.sh` and
  `build_windows.ps1` check it.
- **NNUE networks:** macOS and Linux embed both with `.incbin`; Android and
  iOS embed only the small one (`CHESSLORE_NO_EMBEDDED_BIG_NET`, see Patches)
  and download the big one; MSVC cannot embed, so Windows ships both `.nnue`
  files next to `chesslore.exe`.
  They are never committed: each build downloads them (Windows copies them
  from `ios/Stockfish/src/`, see `tool/release/README.md`).
- **macOS:** no `-flto` (it breaks `.incbin`); NEON for arm64, SSE4.1+POPCNT
  for x86_64.
- **Android:** links with 16 KB page alignment (Google Play requirement).
- Only one engine instance can exist at a time.

## Patches (CHESSLORE PATCH)

Every change to the upstream sources is marked `CHESSLORE PATCH` and listed
with its date in `LICENSES/stockfish-modifications.txt` (shown in the app's
licence page, as GPL-3.0 §5a asks).

- **Optional big net** (size-02): `-DCHESSLORE_NO_EMBEDDED_BIG_NET` embeds
  only the small net (Android, iOS); the app downloads the big one and loads
  it with `setoption name EvalFile value <path>`. Without a loaded big net the
  engine runs small-net-only instead of calling `exit()`, chosen at run time.
  `setoption name ChessLoreSmallNetOnly value true` forces the small net with
  the big one loaded (two devices whose nets differ). With the big net loaded
  and the option off, results are byte-identical to upstream.
- **armeabi-v7a** is built with upstream's armv7-neon flags
  (`-DUSE_NEON=7 -DUSE_POPCNT -mfpu=neon`).

Licence: GPL-3.0 (`LICENSE`).
