import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

import 'ffi.dart';
import 'stockfish_state.dart';

final _logger = Logger('Stockfish');

// Counts nativeInit() calls for the debug-only temp-dir log.
int _nativeInitCallCount = 0;

/// A wrapper for C++ engine.
class Stockfish {
  static Stockfish? _instance;

  final Completer<Stockfish>? completer;

  final _state = _StockfishState();
  final _stdoutController = StreamController<String>.broadcast();
  final _mainPort = ReceivePort();
  final _stdoutPort = ReceivePort();

  // Receives the spawned isolates' control ports so dispose() can kill them.
  final _controlPort = ReceivePort();

  late StreamSubscription<Object?> _mainSubscription;
  late StreamSubscription<Object?> _stdoutSubscription;

  Isolate? _mainIsolate;
  Isolate? _stdoutIsolate;

  Stockfish._({this.completer}) {
    _mainSubscription = _mainPort.listen((message) {
      if (Platform.isWindows) {
        // On Windows this isolate exits right after launching the engine
        // thread, so only an onError payload is fatal; the stdout isolate
        // signals real completion.
        if (message != null) _cleanUp(1);
        return;
      }
      _cleanUp(message is int ? message : 1);
    });
    _stdoutSubscription = _stdoutPort.listen((message) {
      if (message is String) {
        _logger.finest('The stdout isolate sent $message');
        _stdoutController.sink.add(message);
      } else {
        _logger.fine('The stdout isolate sent $message');
        if (Platform.isWindows) {
          // null = normal onExit (engine quit), a List = onError.
          _cleanUp(message == null ? 0 : 1);
        }
      }
    });

    _controlPort.listen((message) {
      if (message is List && message.length == 2) {
        final stdoutInfo = message[0] as List;
        final mainInfo = message[1] as List;
        _stdoutIsolate = Isolate(
          stdoutInfo[0] as SendPort,
          terminateCapability: stdoutInfo[1] as Capability?,
        );
        _mainIsolate = Isolate(
          mainInfo[0] as SendPort,
          terminateCapability: mainInfo[1] as Capability?,
        );
        _logger.fine('Isolate handles received — kill-on-dispose enabled');
      }
    });

    // nativeInit() runs here on the long-lived isolate, not on compute()'s
    // short-lived one. It overwrites ffi.cpp's global pipes, so a second call
    // while an old engine runs breaks it; the call count is logged.
    _nativeInitCallCount++;
    if (kDebugMode) {
      try {
        _diagFile('chesslore_native_init_calls.txt').writeAsStringSync(
            '${DateTime.now().toIso8601String()} nativeInit() call #$_nativeInitCallCount\n',
            mode: FileMode.append);
      } catch (_) {}
    }

    final initResult = nativeInit();
    if (initResult != 0) {
      _logger.severe('nativeInit failed: initResult=$initResult');
      _state._setValue(StockfishState.error);
      return;
    }

    unawaited(
      compute(_spawnIsolates, [
        _mainPort.sendPort,
        _stdoutPort.sendPort,
        _controlPort.sendPort,
      ]).then(
        (success) {
          final state = success ? StockfishState.ready : StockfishState.error;
          _logger.fine('The init isolate reported $state');
          _state._setValue(state);
          if (state == StockfishState.ready) {
            completer?.complete(this);
          }
        },
        onError: (Object error, StackTrace st) {
          _logger.severe('The init isolate encountered an error $error');
          if (kDebugMode) {
            try {
              _diagFile('chesslore_stockfish_init_error.txt')
                  .writeAsStringSync('${error.runtimeType}: $error\n\n$st');
            } catch (_) {}
          }
          _cleanUp(1);
        },
      ),
    );
  }

  /// Creates a C++ engine.
  ///
  /// Throws a [StateError] if an active instance is being used.
  /// Owner must [dispose] it before a new instance can be created.
  factory Stockfish() {
    if (_instance != null) {
      throw StateError('Multiple instances are not supported, yet.');
    }

    _instance = Stockfish._();
    return _instance!;
  }

  /// The current state of the underlying C++ engine.
  ValueListenable<StockfishState> get state => _state;

  /// The standard output stream.
  Stream<String> get stdout => _stdoutController.stream;

  /// The standard input sink.
  set stdin(String line) {
    final stateValue = _state.value;
    if (stateValue != StockfishState.ready) {
      throw StateError('Stockfish is not ready ($stateValue)');
    }

    final pointer = '$line\n'.toNativeUtf8();
    nativeStdinWrite(pointer);
    calloc.free(pointer);
  }

  /// Stops the C++ engine.
  ///
  /// Waits (up to 2 s) for the native thread to finish, so a new instance
  /// cannot overwrite the shared pipes under it. Closing stdin gives the
  /// blocked read an EOF; Isolate.kill cannot interrupt an FFI call.
  Future<void> dispose() async {
    try {
      nativeCloseStdinWriteEnd();
    } catch (_) {}

    try {
      await _cleanUpCompleter.future.timeout(const Duration(seconds: 2));
    } catch (_) {}

    // Backstop in case the native thread never returned.
    _mainIsolate?.kill(priority: Isolate.immediate);
    _stdoutIsolate?.kill(priority: Isolate.immediate);
    _mainIsolate = null;
    _stdoutIsolate = null;

    _controlPort.close();
    _mainPort.close();
    _stdoutPort.close();

    _cleanUp(0);
  }

  // The main isolate reports both its exit code and onExit; the second call
  // must not overwrite a clean exit with an error.
  bool _cleanedUp = false;

  final _cleanUpCompleter = Completer<void>();

  void _cleanUp(int exitCode) {
    if (_cleanedUp) return;
    _cleanedUp = true;

    unawaited(_stdoutController.close());
    unawaited(_mainSubscription.cancel());
    unawaited(_stdoutSubscription.cancel());

    _state._setValue(
        exitCode == 0 ? StockfishState.disposed : StockfishState.error);

    _instance = null;

    if (!_cleanUpCompleter.isCompleted) _cleanUpCompleter.complete();
  }
}

/// Creates a C++ engine asynchronously.
///
/// Unlike [Stockfish.new], completes only once the engine is ready.
Future<Stockfish> stockfishAsync() {
  if (Stockfish._instance != null) {
    return Future.error(StateError('Only one instance can be used at a time'));
  }

  final completer = Completer<Stockfish>();
  Stockfish._instance = Stockfish._(completer: completer);
  return completer.future;
}

class _StockfishState extends ChangeNotifier
    implements ValueListenable<StockfishState> {
  StockfishState _value = StockfishState.starting;

  @override
  StockfishState get value => _value;

  void _setValue(StockfishState v) {
    if (v == _value) return;
    _value = v;
    notifyListeners();
  }
}

void _isolateMain(SendPort mainPort) {
  if (Platform.isWindows) {
    // Runs the engine on a detached native thread and returns at once.
    nativeMainStartAsync!();
    return;
  }

  final exitCode = nativeMain();
  mainPort.send(exitCode);

  _logger.fine('nativeMain returns $exitCode');
}

Future<void> _isolateStdout(SendPort stdoutPort) async {
  if (Platform.isWindows) {
    return _isolateStdoutWindowsPoll(stdoutPort);
  }

  String previous = '';

  while (true) {
    final pointer = nativeStdoutRead();

    if (pointer.address == 0) {
      _logger.fine('nativeStdoutRead returns NULL');
      return;
    }

    String chunk;
    try {
      chunk = pointer.toDartString();
    } catch (_) {
      // Invalid UTF-8 from NNUE binary output — skip this chunk and keep reading.
      continue;
    }
    final data = previous + chunk;
    final lines = data.split('\n');
    previous = lines.removeLast();
    for (final line in lines) {
      stdoutPort.send(line);
    }
  }
}

// Windows: polls instead of blocking so the isolate's event loop keeps
// running; a blocked isolate never checks in with the VM there.
Future<void> _isolateStdoutWindowsPoll(SendPort stdoutPort) async {
  String previous = '';

  while (true) {
    final pointer = nativeStdoutReadPoll!();

    if (pointer.address == 0) {
      _logger.fine('nativeStdoutReadPoll returns NULL');
      return;
    }

    if (pointer.address == 1) {
      // Sentinel: no data yet, pipe still open — keep polling.
      await Future<void>.delayed(const Duration(milliseconds: 10));
      continue;
    }

    String chunk;
    try {
      chunk = pointer.toDartString();
    } catch (_) {
      // Invalid UTF-8 from NNUE binary output — skip this chunk and keep reading.
      continue;
    }
    final data = previous + chunk;
    final lines = data.split('\n');
    previous = lines.removeLast();
    for (final line in lines) {
      stdoutPort.send(line);
    }
  }
}

// Debug builds only: diagnostic log files in the system temp directory.
File _diagFile(String name) =>
    File('${Directory.systemTemp.path}${Platform.pathSeparator}$name');

void _writeSpawnDiag(String label, Object detail) {
  if (!kDebugMode) return;
  try {
    _diagFile('chesslore_stockfish_init_error.txt')
        .writeAsStringSync('$label: $detail');
  } catch (_) {}
}

Future<bool> _spawnIsolates(List<SendPort> ports) async {
  final mainPort = ports[0];
  final stdoutPort = ports[1];
  final controlPort = ports.length > 2 ? ports[2] : null;

  Isolate stdoutIsolate;
  try {
    // Without onError/onExit an isolate dies silently and the engine looks
    // healthy forever.
    stdoutIsolate = await Isolate.spawn(
      _isolateStdout,
      stdoutPort,
      onError: stdoutPort,
      onExit: stdoutPort,
    );
  } catch (error) {
    _logger.severe('Failed to spawn stdout isolate: $error');
    _writeSpawnDiag('stdout isolate spawn failed', error);
    return false;
  }

  Isolate mainIsolate;
  try {
    mainIsolate = await Isolate.spawn(
      _isolateMain,
      mainPort,
      onError: mainPort,
      onExit: mainPort,
    );
  } catch (error) {
    _logger.severe('Failed to spawn main isolate: $error');
    _writeSpawnDiag('main isolate spawn failed', error);
    return false;
  }
  _writeSpawnDiag('both isolates spawned OK', 'no error');

  controlPort?.send([
    [stdoutIsolate.controlPort, stdoutIsolate.terminateCapability],
    [mainIsolate.controlPort, mainIsolate.terminateCapability],
  ]);

  return true;
}
