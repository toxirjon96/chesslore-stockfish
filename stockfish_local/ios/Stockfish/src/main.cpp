/*
  Stockfish, a UCI chess playing engine derived from Glaurung 2.1
  Copyright (C) 2004-2026 The Stockfish developers (see AUTHORS file)

  Stockfish is free software: you can redistribute it and/or modify
  it under the terms of the GNU General Public License as published by
  the Free Software Foundation, either version 3 of the License, or
  (at your option) any later version.

  Stockfish is distributed in the hope that it will be useful,
  but WITHOUT ANY WARRANTY; without even the implied warranty of
  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
  GNU General Public License for more details.

  You should have received a copy of the GNU General Public License
  along with this program.  If not, see <http://www.gnu.org/licenses/>.
*/

#include <iostream>
#include <memory>

#include "bitboard.h"
#include "misc.h"
#include "position.h"
#include "tune.h"
#include "uci.h"

using namespace Stockfish;

// Named distinctly from the standard "main" symbol on purpose: on Linux this
// object file (and everything in this translation unit) is linked into
// libstockfish.so, which gets dlopen'd into the SAME process as the app's own
// executable (linux/runner/main.cc, which also — necessarily — defines a
// global `main`). ELF's default symbol resolution binds an unresolved
// reference to a GLOBAL symbol from within a shared library to the MAIN
// EXECUTABLE's definition first, ahead of the shared library's own — so
// ffi.cpp's call to a function literally named `main` was silently invoking
// the app's own main() (re-entering g_application_run() on the calling
// isolate's thread) instead of ever starting the chess engine. Confirmed via
// `LD_DEBUG=bindings`: "binding file .../libstockfish.so to ./chesslore:
// normal symbol `main`". Renaming this one symbol removes the collision
// entirely, on every platform, without relying on linker visibility flags.
int stockfish_engine_main(int argc, char* argv[]) {
    std::cout << engine_info() << std::endl;

    Bitboards::init();
    Position::init();

    auto uci = std::make_unique<UCIEngine>(argc, argv);

    Tune::init(uci->engine_options());

    uci->loop();

    return 0;
}
