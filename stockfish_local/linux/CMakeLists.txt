cmake_minimum_required(VERSION 3.10)

set(PROJECT_NAME "stockfish")
project(${PROJECT_NAME} LANGUAGES CXX)

# Must match the name generated_plugins.cmake links against (${plugin}_plugin).
set(PLUGIN_NAME "stockfish_plugin")

set(STOCKFISH_SRC_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../ios/Stockfish/src")
set(FFI_SRC_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../ios/FlutterStockfish")

# Every Stockfish .cpp (core, nnue, syzygy), as on Android.
file(GLOB_RECURSE STOCKFISH_SOURCES "${STOCKFISH_SRC_DIR}/*.cpp")

# NNUE networks are embedded with .incbin (GCC/Clang; MSVC cannot, so Windows
# ships them as files). Downloaded into the build dir, never committed.
set(NNUE_DIR "${CMAKE_CURRENT_BINARY_DIR}/nnue")
file(MAKE_DIRECTORY "${NNUE_DIR}")
foreach(nnue_file nn-c288c895ea92.nnue nn-37f18f62d772.nnue)
  if(NOT EXISTS "${NNUE_DIR}/${nnue_file}")
    file(DOWNLOAD "https://tests.stockfishchess.org/api/nn/${nnue_file}"
      "${NNUE_DIR}/${nnue_file}"
      STATUS nnue_download_status)
    list(GET nnue_download_status 0 nnue_download_code)
    if(NOT nnue_download_code EQUAL 0)
      file(REMOVE "${NNUE_DIR}/${nnue_file}")
      message(FATAL_ERROR "Failed to download ${nnue_file}: ${nnue_download_status}")
    endif()
  endif()
endforeach()

add_library(${PLUGIN_NAME} SHARED
  "include/stockfish/stockfish_plugin.h"
  "stockfish_plugin.cc"
  "${FFI_SRC_DIR}/ffi.cpp"
  ${STOCKFISH_SOURCES}
)

target_include_directories(${PLUGIN_NAME} PRIVATE "${STOCKFISH_SRC_DIR}")
target_include_directories(${PLUGIN_NAME} INTERFACE "${CMAKE_CURRENT_SOURCE_DIR}/include")

target_compile_features(${PLUGIN_NAME} PRIVATE cxx_std_20)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)

# .incbin searches the assembler's include path: pass NNUE_DIR as both -I and
# -Wa,-I so either toolchain behaviour finds it.
set_source_files_properties("${STOCKFISH_SRC_DIR}/nnue/network.cpp" PROPERTIES
  COMPILE_OPTIONS "-I${NNUE_DIR};-Wa,-I${NNUE_DIR}")

# GCC/Clang do not auto-detect IS_64BIT/USE_POPCNT. POPCNT is a safe x86_64
# baseline; AVX2/BMI2 would crash older CPUs. No USE_PTHREADS: glibc's 8 MB
# default stack is already what Stockfish needs, so std::thread is fine.
target_compile_options(${PLUGIN_NAME} PRIVATE -DIS_64BIT -DUSE_POPCNT)
# Optimised in Debug builds too: an -O0 engine is ~60x slower.
target_compile_options(${PLUGIN_NAME} PRIVATE -fno-exceptions -DNDEBUG -O3)

# No apply_standard_settings(): its -Wall -Werror would fail on warnings in
# the vendored Stockfish sources.
set_target_properties(${PLUGIN_NAME} PROPERTIES
  OUTPUT_NAME "stockfish"
  CXX_VISIBILITY_PRESET default
)

target_link_libraries(${PLUGIN_NAME} PRIVATE flutter)
target_link_libraries(${PLUGIN_NAME} PRIVATE PkgConfig::GTK)

# List of absolute paths to libraries that should be bundled with the
# plugin. Read by generated_plugins.cmake as ${plugin}_bundled_libraries.
set(stockfish_bundled_libraries "" PARENT_SCOPE)
