# The Flutter tooling requires that developers have a version of Visual
# Studio installed that includes CMake 3.14 or later. You should not
# increase this version, as doing so will cause the plugin to fail to
# compile for some customers of the plugin.
cmake_minimum_required(VERSION 3.14)

# Required for MSVC_RUNTIME_LIBRARY (set below) to take effect; must be set
# before the project() call. Without this, CMake ignores the property and
# this plugin's DLL can end up with a different CRT than flutter_windows.dll
# and the app's other plugins, which crashes at startup (_pgmptr assertion).
cmake_policy(SET CMP0091 NEW)

set(PROJECT_NAME "stockfish")
project(${PROJECT_NAME} LANGUAGES CXX)

# Must match the name generated_plugins.cmake links against (${plugin}_plugin).
set(PLUGIN_NAME "stockfish_plugin")

set(STOCKFISH_SRC_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../ios/Stockfish/src")
set(FFI_SRC_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../ios/FlutterStockfish")

# Every Stockfish .cpp (core, nnue, syzygy), as on Android.
file(GLOB_RECURSE STOCKFISH_SOURCES "${STOCKFISH_SRC_DIR}/*.cpp")

add_library(${PLUGIN_NAME} SHARED
  "include/stockfish/stockfish_plugin_c_api.h"
  "stockfish_plugin_c_api.cpp"
  "stockfish_plugin.h"
  "stockfish_plugin.cpp"
  "${FFI_SRC_DIR}/ffi.cpp"
  ${STOCKFISH_SOURCES}
)

target_include_directories(${PLUGIN_NAME} PRIVATE "${STOCKFISH_SRC_DIR}")
target_include_directories(${PLUGIN_NAME} INTERFACE "${CMAKE_CURRENT_SOURCE_DIR}/include")

target_compile_features(${PLUGIN_NAME} PRIVATE cxx_std_20)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)

# Deliberately NOT defining USE_PTHREADS: thread_win32_osx.h only requires
# pthread.h when __APPLE__/__MINGW32__/__MINGW64__/USE_PTHREADS is defined;
# otherwise it falls back to std::thread, which is what we want under MSVC.
#
# No apply_standard_settings(): its /W4 /WX and _HAS_EXCEPTIONS=0 do not suit
# the vendored Stockfish sources; /EHsc keeps exceptions working.
if(MSVC)
  # /bigobj: the templated nnue/ code can exceed the default .obj section count.
  # /FS: allow concurrent writes to the shared .pdb during a parallel build.
  # /EHsc: standard C++ exception handling.
  target_compile_options(${PLUGIN_NAME} PRIVATE /bigobj /FS /EHsc /std:c++20)
endif()

set_target_properties(${PLUGIN_NAME} PROPERTIES
  OUTPUT_NAME "stockfish"
  WINDOWS_EXPORT_ALL_SYMBOLS ON
  MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>DLL"
)

target_link_libraries(${PLUGIN_NAME} PRIVATE flutter flutter_wrapper_plugin)

# List of absolute paths to libraries that should be bundled with the
# plugin. Read by generated_plugins.cmake as ${plugin}_bundled_libraries.
set(stockfish_bundled_libraries "" PARENT_SCOPE)