# Stockfish as shipped in ChessLore

This is the complete corresponding source of the Stockfish chess engine
included in the ChessLore app (Android, iOS, macOS, Windows, Linux), published
under the GNU General Public License, version 3 (`Copying.txt`).

Stockfish is Copyright (C) 2004-2026 The Stockfish developers; the list of
authors is in the upstream sources: https://github.com/official-stockfish/Stockfish
(file `AUTHORS`). ChessLore is based on Stockfish 18.

`SOURCE.txt` names the ChessLore release this copy comes from.

## What ChessLore changed

Every change to the upstream engine sources is marked `CHESSLORE PATCH` in the
code (`grep -rn "CHESSLORE PATCH" stockfish_local/ios/Stockfish/src`) and
listed with its date in `MODIFICATIONS.txt`. In short:

- **Runs inside the app.** The engine is a library, not a program: the entry
  point is `stockfish_engine_main` (never `main`), and a bridge
  (`stockfish_local/ios/FlutterStockfish/ffi.cpp`) connects its standard input
  and output to the app through pipes (Dart FFI, `stockfish_local/lib/`).
- **Optional big network.** Built with `-DCHESSLORE_NO_EMBEDDED_BIG_NET`
  (Android, iOS), only the small NNUE network is embedded; the app downloads
  the big one and loads it with `setoption name EvalFile value <path>`.
  Without it the engine evaluates with the small network instead of exiting.
  The UCI option `ChessLoreSmallNetOnly` forces the small network. With the
  big network loaded and the option off, results are identical to upstream.
- A failed network reload keeps the network already loaded, and a missing big
  network is reported instead of ending the program (the engine runs inside
  the app's process).

`stockfish_local/README.md` has the details.

## Layout

| Path | What |
|---|---|
| `stockfish_local/ios/Stockfish/src/` | The engine sources (shared by every platform) |
| `stockfish_local/ios/FlutterStockfish/` | The FFI bridge |
| `stockfish_local/lib/` | The Dart side (FFI bindings) |
| `stockfish_local/android/` | Android build (Gradle + CMake, NDK) |
| `stockfish_local/ios/stockfish.podspec` | iOS build (CocoaPods) |
| `macos/stockfish_pod/` | macOS build (CocoaPods; syncs its sources from `stockfish_local/ios/`) |
| `stockfish_local/linux/` | Linux build (CMake) |
| `stockfish_local/windows/` | Windows build (CMake, MSVC) |

## How it is built

It is a Flutter plugin. In a Flutter app, add it as a path dependency
(`stockfish: path: <this folder>/stockfish_local`) and build the app for the
platform as usual (`flutter build apk`, `flutter build ios`,
`flutter build macos`, `flutter build linux`, `flutter build windows`).

For macOS, the app's Podfile copies `stockfish_local/ios/FlutterStockfish` and
`stockfish_local/ios/Stockfish` into `macos/stockfish_pod/Sources/` before
`pod install` (rsync), then builds `pod 'stockfish_macos', :path =>
'stockfish_pod'` as a dynamic framework.

The NNUE networks are downloaded during the build from
`https://tests.stockfishchess.org/api/nn/<name>`:

- `nn-37f18f62d772.nnue` (small): embedded on every platform;
- `nn-c288c895ea92.nnue` (big): embedded on macOS and Linux, shipped next to
  the program on Windows, downloaded by the app on Android and iOS.

The upstream `Makefile` is not used and not included: the CMake files and
podspecs above are the build scripts ChessLore uses. Each platform's compiler
flags are in them (for example NEON on arm64, SSE4.1 and POPCNT on x86_64,
16 KB page alignment on Android).
