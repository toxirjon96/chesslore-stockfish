#include "include/stockfish/stockfish_plugin.h"

#define STOCKFISH_PLUGIN(obj)                                     \
  (G_TYPE_CHECK_INSTANCE_CAST((obj), stockfish_plugin_get_type(), \
                               StockfishPlugin))

struct _StockfishPlugin {
  GObject parent_instance;
};

G_DEFINE_TYPE(StockfishPlugin, stockfish_plugin, g_object_get_type())

static void stockfish_plugin_dispose(GObject* object) {
  G_OBJECT_CLASS(stockfish_plugin_parent_class)->dispose(object);
}

static void stockfish_plugin_class_init(StockfishPluginClass* klass) {
  G_OBJECT_CLASS(klass)->dispose = stockfish_plugin_dispose;
}

static void stockfish_plugin_init(StockfishPlugin* self) {}

void stockfish_plugin_register_with_registrar(FlPluginRegistrar* registrar) {
  StockfishPlugin* plugin = STOCKFISH_PLUGIN(
      g_object_new(stockfish_plugin_get_type(), nullptr));
  g_object_unref(plugin);
}
