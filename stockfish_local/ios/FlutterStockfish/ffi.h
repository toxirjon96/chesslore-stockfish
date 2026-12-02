#if defined(_WIN32)
  #define FFI_PLUGIN_EXPORT __declspec(dllexport)
#else
  #define FFI_PLUGIN_EXPORT __attribute__((visibility("default"))) __attribute__((used))
#endif

#ifdef __cplusplus
extern "C" FFI_PLUGIN_EXPORT
#endif
int
stockfish_init();

#ifdef __cplusplus
extern "C" FFI_PLUGIN_EXPORT
#endif
int
stockfish_main();

// Windows only (defined under _WIN32): stockfish_main() blocks its thread for
// the engine's lifetime, which hung startup when an isolate called it first;
// this runs the engine on a detached native thread and returns at once.
#ifdef __cplusplus
extern "C" FFI_PLUGIN_EXPORT
#endif
int
stockfish_main_start_async();

#ifdef __cplusplus
extern "C" FFI_PLUGIN_EXPORT
#endif
ssize_t
stockfish_stdin_write(char *data);

#ifdef __cplusplus
extern "C" FFI_PLUGIN_EXPORT
#endif
char *
stockfish_stdout_read();

// Windows only: non-blocking stockfish_stdout_read().
#ifdef __cplusplus
extern "C" FFI_PLUGIN_EXPORT
#endif
char *
stockfish_stdout_read_poll();

// Closes the engine's stdin pipe (EOF), which ends it even when "quit" cannot
// be sent.
#ifdef __cplusplus
extern "C" FFI_PLUGIN_EXPORT
#endif
void
stockfish_close_stdin_write_end();
