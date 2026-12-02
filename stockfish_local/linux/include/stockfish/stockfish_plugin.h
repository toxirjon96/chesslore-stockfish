#ifndef FLUTTER_PLUGIN_STOCKFISH_PLUGIN_H_
#define FLUTTER_PLUGIN_STOCKFISH_PLUGIN_H_

#include <flutter_linux/flutter_linux.h>

G_BEGIN_DECLS

#ifdef FLUTTER_PLUGIN_IMPL
#define FLUTTER_PLUGIN_EXPORT __attribute__((visibility("default")))
#else
#define FLUTTER_PLUGIN_EXPORT
#endif

typedef struct _StockfishPlugin StockfishPlugin;
typedef struct {
  GObjectClass parent_class;
} StockfishPluginClass;

FLUTTER_PLUGIN_EXPORT GType stockfish_plugin_get_type();

// No-op registrant. The engine is driven entirely through the FFI symbols
// exported by ffi.cpp (looked up via dart:ffi's DynamicLibrary.process(),
// which resolves symbols from any shared object already loaded into the
// process — see ../lib/src/ffi.dart), not through a method channel. This
// class only exists so the plugin build system builds and links
// libstockfish_plugin.so, mirroring the empty StockfishPlugin.java /
// StockfishPlugin.mm / ../windows/stockfish_plugin.cpp registrants on the
// other platforms.
FLUTTER_PLUGIN_EXPORT void stockfish_plugin_register_with_registrar(
    FlPluginRegistrar* registrar);

G_END_DECLS

#endif  // FLUTTER_PLUGIN_STOCKFISH_PLUGIN_H_
