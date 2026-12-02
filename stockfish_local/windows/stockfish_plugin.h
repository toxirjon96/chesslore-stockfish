#ifndef FLUTTER_PLUGIN_STOCKFISH_PLUGIN_H_
#define FLUTTER_PLUGIN_STOCKFISH_PLUGIN_H_

#include <flutter/plugin_registrar_windows.h>

namespace stockfish {

// No-op registrant. The engine is driven entirely through the FFI symbols
// exported by ffi.cpp (looked up via dart:ffi), not through a method
// channel. This class only exists so the plugin build system builds and
// links stockfish.dll, mirroring the empty StockfishPlugin.java /
// StockfishPlugin.mm registrants on Android/iOS.
class StockfishPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrarWindows *registrar);

  StockfishPlugin();

  virtual ~StockfishPlugin();

  StockfishPlugin(const StockfishPlugin &) = delete;
  StockfishPlugin &operator=(const StockfishPlugin &) = delete;
};

}  // namespace stockfish

#endif  // FLUTTER_PLUGIN_STOCKFISH_PLUGIN_H_