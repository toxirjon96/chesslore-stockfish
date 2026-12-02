import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

// On Windows stockfish.dll is a separate plugin DLL that
// DynamicLibrary.process() cannot see, so it must be opened by name.
final _nativeLib = Platform.isAndroid
    ? DynamicLibrary.open('libstockfish.so')
    : Platform.isWindows
        ? DynamicLibrary.open('stockfish.dll')
        : DynamicLibrary.process();

final int Function() nativeInit = _nativeLib
    .lookup<NativeFunction<Int32 Function()>>('stockfish_init')
    .asFunction();

final int Function() nativeMain = _nativeLib
    .lookup<NativeFunction<Int32 Function()>>('stockfish_main')
    .asFunction();

// Windows only; the symbol does not exist elsewhere (see ffi.h).
final int Function()? nativeMainStartAsync = Platform.isWindows
    ? _nativeLib
        .lookup<NativeFunction<Int32 Function()>>('stockfish_main_start_async')
        .asFunction()
    : null;

final int Function(Pointer<Utf8>) nativeStdinWrite = _nativeLib
    .lookup<NativeFunction<IntPtr Function(Pointer<Utf8>)>>(
        'stockfish_stdin_write')
    .asFunction();

final Pointer<Utf8> Function() nativeStdoutRead = _nativeLib
    .lookup<NativeFunction<Pointer<Utf8> Function()>>('stockfish_stdout_read')
    .asFunction();

// Windows only (see ffi.h).
final Pointer<Utf8> Function()? nativeStdoutReadPoll = Platform.isWindows
    ? _nativeLib
        .lookup<NativeFunction<Pointer<Utf8> Function()>>(
            'stockfish_stdout_read_poll')
        .asFunction()
    : null;

// Gives the engine's stdin an EOF whatever its state (see ffi.h).
final void Function() nativeCloseStdinWriteEnd = _nativeLib
    .lookup<NativeFunction<Void Function()>>('stockfish_close_stdin_write_end')
    .asFunction();
