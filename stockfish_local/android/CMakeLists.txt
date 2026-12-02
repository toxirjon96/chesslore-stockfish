cmake_minimum_required(VERSION 3.4.1)

# Enable 16KB page size support for Android (required for Google Play)
add_link_options(-Wl,-z,max-page-size=16384)
add_link_options(-Wl,-z,common-page-size=16384)

file(GLOB_RECURSE cppPaths "../ios/Stockfish/src/*.cpp")
add_library(
  stockfish
  SHARED
  ../ios/FlutterStockfish/ffi.cpp
  ${cppPaths}
)

# Optimised in Debug builds too: an -O0 engine is ~60x slower,
# which made a debug run's whole-game review time out on every position.
# Only the small net is embedded; the app downloads the big one and loads it
# with `setoption name EvalFile` (CHESSLORE PATCH, optional big net).
target_compile_options(stockfish PRIVATE -fno-exceptions -DUSE_PTHREADS -DNDEBUG -O3 -DCHESSLORE_NO_EMBEDDED_BIG_NET)
if(ANDROID_ABI STREQUAL arm64-v8a)
  target_compile_options(stockfish PRIVATE -DIS_64BIT -DUSE_POPCNT -DUSE_NEON=8)
elseif(ANDROID_ABI STREQUAL armeabi-v7a)
  # Upstream's armv7-neon build (32-bit: no IS_64BIT).
  target_compile_options(stockfish PRIVATE -DUSE_POPCNT -DUSE_NEON=7 -mfpu=neon)
endif()

file(DOWNLOAD https://tests.stockfishchess.org/api/nn/nn-37f18f62d772.nnue ${CMAKE_BINARY_DIR}/nn-37f18f62d772.nnue
  EXPECTED_HASH SHA256=37f18f62d772f3107e1d6aaca3898c130c3c86f2ab63e6555fbbca20635a899d)
