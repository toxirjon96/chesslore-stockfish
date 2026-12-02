Pod::Spec.new do |s|
  s.name             = 'stockfish_macos'
  s.version          = '1.8.1'
  s.summary          = 'Stockfish chess engine — macOS native FFI bridge'
  s.homepage         = 'https://github.com/ArjanAswal/stockfish'
  s.license          = { :type => 'GPL-3.0' }
  s.author           = { 'Chesslore' => 'dev@chesslore.com' }
  s.source           = { :path => '.' }
  s.platform              = :osx, '12.0'
  s.osx.deployment_target = '12.0'

  # Sources are copied into this pod directory by the Podfile pre_install hook.
  s.source_files = [
    'Sources/FlutterStockfish/*.{h,cpp}',
    'Sources/Stockfish/src/*.{h,cpp}',
    'Sources/Stockfish/src/nnue/**/*.{h,cpp}',
    'Sources/Stockfish/src/syzygy/**/*.{h,cpp}',
    'Sources/Stockfish/src/incbin/incbin.h',
  ]
  s.exclude_files = 'Sources/Stockfish/src/incbin/UNLICENCE'

  s.libraries = 'c++'

  # Download NNUE weight files before compilation.
  # The .incbin directive in network.cpp resolves relative to the -I include
  # path, so we download into the Stockfish src directory.
  s.script_phases = [
    {
      :name               => 'Download NNUE weights',
      :execution_position => :before_compile,
      :script             => <<~BASH
        set -e
        NNUE_DIR="${PODS_TARGET_SRCROOT}/Sources/Stockfish/src"
        [ -e "$NNUE_DIR/nn-c288c895ea92.nnue" ] || \
          curl -fsSL -o "$NNUE_DIR/nn-c288c895ea92.nnue" \
          'https://tests.stockfishchess.org/api/nn/nn-c288c895ea92.nnue'
        [ -e "$NNUE_DIR/nn-37f18f62d772.nnue" ] || \
          curl -fsSL -o "$NNUE_DIR/nn-37f18f62d772.nnue" \
          'https://tests.stockfishchess.org/api/nn/nn-37f18f62d772.nnue'
      BASH
    }
  ]

  # Release builds are universal (arm64 + x86_64). NEON exists only on arm64:
  # passing -DUSE_NEON to the x86_64 slice made Stockfish include
  # <arm_neon.h> there and the release build failed (games-15 §4.3). So the
  # SIMD flags are per architecture:
  # - arm64: NEON (USE_NEON=8, as before);
  # - x86_64: SSE4.1 + POPCNT, Stockfish's "x86-64-sse41-popcnt" target —
  #   the widest SIMD every Intel Mac that runs macOS 12 has (the late-2013
  #   Mac Pro is supported by Monterey and has no AVX2).
  #
  # The per-architecture part is its own setting, SF_SIMD_FLAGS, pulled into
  # the Release flags: one condition per setting keeps the xcconfig simple.
  s.pod_target_xcconfig = {
    'CLANG_CXX_LANGUAGE_STANDARD'          => 'c++17',
    'CLANG_CXX_LIBRARY'                    => 'libc++',
    'SF_SIMD_FLAGS[arch=arm64]'            => '-DUSE_NEON=8',
    'SF_SIMD_FLAGS[arch=x86_64]'           => '-DUSE_SSE41 -msse4.1 -DUSE_SSSE3 -mssse3 -DUSE_SSE2 -msse2 -mpopcnt',
    # -I path lets .incbin in network.cpp find the .nnue files.
    # Debug builds compile the engine optimised too: at -O0 and
    # without NEON a depth-20 search took 58 s instead of 0.9 s, so a debug
    # run's whole-game review timed out on every position.
    'GCC_OPTIMIZATION_LEVEL[config=Debug]' => '3',
    'OTHER_CPLUSPLUSFLAGS[config=Debug]' => '$(inherited) -fno-exceptions -std=c++17 -DUSE_PTHREADS -DNDEBUG -O3 -DIS_64BIT -DUSE_POPCNT $(SF_SIMD_FLAGS) -I"${PODS_TARGET_SRCROOT}/Sources/Stockfish/src"',
    # No -flto: with LTO, clang parses the module's inline assembly to build
    # its symbol table WITHOUT the -I paths, so Stockfish's
    # `.incbin "nn-*.nnue"` (the embedded network) cannot be found and the
    # Release build fails on both architectures.
    'OTHER_CPLUSPLUSFLAGS[config=Release]' => '$(inherited) -fno-exceptions -std=c++17 -DUSE_PTHREADS -DNDEBUG -O3 -DIS_64BIT -DUSE_POPCNT $(SF_SIMD_FLAGS) -I"${PODS_TARGET_SRCROOT}/Sources/Stockfish/src"',
    # Profile (flutter drive --profile, DevTools) needs the same flags, or
    # .incbin cannot find the networks and the build fails.
    'OTHER_CPLUSPLUSFLAGS[config=Profile]' => '$(inherited) -fno-exceptions -std=c++17 -DUSE_PTHREADS -DNDEBUG -O3 -DIS_64BIT -DUSE_POPCNT $(SF_SIMD_FLAGS) -I"${PODS_TARGET_SRCROOT}/Sources/Stockfish/src"',
    'GCC_SYMBOLS_PRIVATE_EXTERN'           => 'NO',
  }
end
