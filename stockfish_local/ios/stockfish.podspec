#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint stockfish.podspec' to validate before publishing.
#
#
require 'yaml'

pubspec = YAML.load(File.read(File.join(__dir__, '../pubspec.yaml')))

Pod::Spec.new do |s|
  s.name             = pubspec['name']
  s.version          = pubspec['version']
  s.summary          = pubspec['description']
  s.homepage         = pubspec['homepage']
  s.license          = { :file => '../LICENSE', :type => 'MIT' }
  s.author           = 'Arjan Aswal'
  s.source = { :git => pubspec['repository'], :tag => s.version.to_s }
  s.source_files = 'Classes/**/*', 'FlutterStockfish/*', 'Stockfish/src/**/*'
  s.public_header_files = 'Classes/**/*.h'
  s.exclude_files = 'Stockfish/src/incbin/UNLICENCE'
  s.dependency 'Flutter'
  s.platform = :ios, '12.0'
  s.ios.deployment_target  = '12.0'

  # Additional compiler configuration required for Stockfish
  s.library = 'c++'
  s.script_phase = [
    {
      :execution_position => :before_compile,
      :name => 'Download small nnue',
      :script => "cd \"${PODS_TARGET_SRCROOT}/Stockfish/src\" && [ -e 'nn-37f18f62d772.nnue' ] || curl --location --remote-name 'https://tests.stockfishchess.org/api/nn/nn-37f18f62d772.nnue'"
    },
  ]
  # iOS embeds only the small net (CHESSLORE_NO_EMBEDDED_BIG_NET); the app
  # downloads the big one. macOS (macos/stockfish_pod) still embeds both.
  #
  # Compile flags for the Stockfish sources, on the POD target only (the old
  # `s.xcconfig` also leaked them into the app target).
  #
  # Same fix as macos/stockfish_pod (release-01):
  # - no -flto: with LTO, clang parses the module's inline assembly WITHOUT the
  #   -I paths, so Stockfish's `.incbin "nn-*.nnue"` (the embedded networks)
  #   cannot be found and the Release build fails;
  # - SIMD per architecture: NEON exists only on arm64 (device AND Apple
  #   silicon simulator); the x86_64 simulator gets SSE4.1 + POPCNT instead
  #   of NEON, which made it include <arm_neon.h>.
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    # Flutter.framework does not contain a i386 slice.
    'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386',
    'CLANG_CXX_LANGUAGE_STANDARD' => 'c++17',
    'CLANG_CXX_LIBRARY' => 'libc++',
    'SF_SIMD_FLAGS[arch=arm64]' => '-DUSE_NEON=8',
    'SF_SIMD_FLAGS[arch=x86_64]' => '-DUSE_SSE41 -msse4.1 -DUSE_SSSE3 -mssse3 -DUSE_SSE2 -msse2 -mpopcnt',
    # Debug builds compile the engine optimised too: at -O0 and
    # without NEON a depth-20 search took 58 s instead of 0.9 s, so a debug
    # run's whole-game review timed out on every position.
    'GCC_OPTIMIZATION_LEVEL[config=Debug]' => '3',
    'OTHER_CPLUSPLUSFLAGS[config=Debug]' => '$(inherited) -fno-exceptions -std=c++17 -DUSE_PTHREADS -DNDEBUG -O3 -DIS_64BIT -DUSE_POPCNT -DCHESSLORE_NO_EMBEDDED_BIG_NET $(SF_SIMD_FLAGS) -I"${PODS_TARGET_SRCROOT}/Stockfish/src"',
    'OTHER_CPLUSPLUSFLAGS[config=Profile]' => '$(inherited) -fno-exceptions -std=c++17 -DUSE_PTHREADS -DNDEBUG -O3 -DIS_64BIT -DUSE_POPCNT -DCHESSLORE_NO_EMBEDDED_BIG_NET $(SF_SIMD_FLAGS) -I"${PODS_TARGET_SRCROOT}/Stockfish/src"',
    'OTHER_CPLUSPLUSFLAGS[config=Release]' => '$(inherited) -fno-exceptions -std=c++17 -DUSE_PTHREADS -DNDEBUG -O3 -DIS_64BIT -DUSE_POPCNT -DCHESSLORE_NO_EMBEDDED_BIG_NET $(SF_SIMD_FLAGS) -I"${PODS_TARGET_SRCROOT}/Stockfish/src"',
  }
end
