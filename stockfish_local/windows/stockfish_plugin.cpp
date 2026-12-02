#include "stockfish_plugin.h"

namespace stockfish {

void StockfishPlugin::RegisterWithRegistrar(flutter::PluginRegistrarWindows *registrar) {
  auto plugin = std::make_unique<StockfishPlugin>();
  registrar->AddPlugin(std::move(plugin));
}

StockfishPlugin::StockfishPlugin() {}

StockfishPlugin::~StockfishPlugin() {}

}  // namespace stockfish