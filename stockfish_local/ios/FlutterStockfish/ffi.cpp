#include <iostream>
#include <stdio.h>

#ifdef _WIN32
#include <io.h>       // _pipe, _dup2, _read, _write, _get_osfhandle
#include <fcntl.h>    // _O_BINARY
#include <BaseTsd.h>  // SSIZE_T
// NOMINMAX: windows.h's min/max macros break std::max in the Stockfish headers.
#ifndef NOMINMAX
#define NOMINMAX
#endif
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>  // PeekNamedPipe
typedef SSIZE_T ssize_t;
#define STDIN_FILENO 0
#define STDOUT_FILENO 1
#else
#include <unistd.h>
#endif

#include "../Stockfish/src/bitboard.h"
#include "../Stockfish/src/misc.h"
#include "../Stockfish/src/position.h"
#include "../Stockfish/src/types.h"
#include "../Stockfish/src/uci.h"
#include "../Stockfish/src/tune.h"

#include "ffi.h"

// https://jineshkj.wordpress.com/2006/12/22/how-to-capture-stdin-stdout-and-stderr-of-child-program/
#define NUM_PIPES 2
#define PARENT_WRITE_PIPE 0
#define PARENT_READ_PIPE 1
#define READ_FD 0
#define WRITE_FD 1
#define PARENT_READ_FD (pipes[PARENT_READ_PIPE][READ_FD])
#define PARENT_WRITE_FD (pipes[PARENT_WRITE_PIPE][WRITE_FD])
#define CHILD_READ_FD (pipes[PARENT_WRITE_PIPE][READ_FD])
#define CHILD_WRITE_FD (pipes[PARENT_READ_PIPE][WRITE_FD])

// Never rename to main: on Linux it would bind to the app's own main() (ELF
// interposition). See stockfish_local/README.md.
int stockfish_engine_main(int, char **);

const char *QUITOK = "quitok\n";
int pipes[NUM_PIPES][2];
char buffer[80];

// std::cin/cout bind to the C runtime's stdio once, before our dup2 runs, and
// never rebind; these buffers read/write the current fd directly instead.
class FdInStreamBuf : public std::streambuf
{
public:
  explicit FdInStreamBuf(int fd) : fd_(fd) { setg(buf_, buf_, buf_); }

protected:
  int_type underflow() override
  {
    if (gptr() < egptr())
      return traits_type::to_int_type(*gptr());

#ifdef _WIN32
    int n = _read(fd_, buf_, static_cast<unsigned int>(sizeof(buf_)));
#else
    ssize_t n = read(fd_, buf_, sizeof(buf_));
#endif
    if (n <= 0)
      return traits_type::eof();

    setg(buf_, buf_, buf_ + n);
    return traits_type::to_int_type(*gptr());
  }

private:
  int fd_;
  char buf_[512];
};

class FdOutStreamBuf : public std::streambuf
{
public:
  explicit FdOutStreamBuf(int fd) : fd_(fd) { setp(buf_, buf_ + sizeof(buf_)); }

protected:
  int_type overflow(int_type c) override
  {
    if (flush() == -1)
      return traits_type::eof();
    if (!traits_type::eq_int_type(c, traits_type::eof()))
    {
      char ch = traits_type::to_char_type(c);
#ifdef _WIN32
      _write(fd_, &ch, 1);
#else
      write(fd_, &ch, 1);
#endif
    }
    return traits_type::not_eof(c);
  }

  int sync() override { return flush(); }

private:
  int flush()
  {
    int n = static_cast<int>(pptr() - pbase());
    if (n > 0)
    {
#ifdef _WIN32
      _write(fd_, pbase(), static_cast<unsigned int>(n));
#else
      write(fd_, pbase(), n);
#endif
      setp(buf_, buf_ + sizeof(buf_));
    }
    return 0;
  }

  int fd_;
  char buf_[512];
};

FdInStreamBuf *g_stdinBuf = nullptr;
FdOutStreamBuf *g_stdoutBuf = nullptr;

int stockfish_init()
{
#ifdef _WIN32
  _pipe(pipes[PARENT_READ_PIPE], 8192, _O_BINARY);
  _pipe(pipes[PARENT_WRITE_PIPE], 8192, _O_BINARY);
#else
  pipe(pipes[PARENT_READ_PIPE]);
  pipe(pipes[PARENT_WRITE_PIPE]);
#endif

  return 0;
}

int stockfish_main()
{
#ifdef _WIN32
  _dup2(CHILD_READ_FD, STDIN_FILENO);
  _dup2(CHILD_WRITE_FD, STDOUT_FILENO);
#else
  dup2(CHILD_READ_FD, STDIN_FILENO);
  dup2(CHILD_WRITE_FD, STDOUT_FILENO);
#endif

  // Replace any buffers from a previous start so retries do not leak.
  delete g_stdinBuf;
  delete g_stdoutBuf;
  g_stdinBuf = new FdInStreamBuf(STDIN_FILENO);
  g_stdoutBuf = new FdOutStreamBuf(STDOUT_FILENO);
  std::cin.rdbuf(g_stdinBuf);
  std::cout.rdbuf(g_stdoutBuf);
  std::cin.clear();
  std::cout.clear();

  int argc = 1;
  char argv0[] = "";
  char *argv[] = {argv0};
  int exitCode = stockfish_engine_main(argc, argv);

  std::cout << QUITOK << std::flush;

  return exitCode;
}

#ifdef _WIN32
#include <thread>

static void stockfish_main_thread_body()
{
  _dup2(CHILD_READ_FD, STDIN_FILENO);
  _dup2(CHILD_WRITE_FD, STDOUT_FILENO);

  delete g_stdinBuf;
  delete g_stdoutBuf;
  g_stdinBuf = new FdInStreamBuf(STDIN_FILENO);
  g_stdoutBuf = new FdOutStreamBuf(STDOUT_FILENO);
  std::cin.rdbuf(g_stdinBuf);
  std::cout.rdbuf(g_stdoutBuf);
  std::cin.clear();
  std::cout.clear();

  int argc = 1;
  char argv0[] = "";
  char *argv[] = {argv0};
  stockfish_engine_main(argc, argv);

  std::cout << QUITOK << std::flush;
}

// Runs the engine loop on a detached thread and returns at once (see ffi.h).
int stockfish_main_start_async()
{
  std::thread(stockfish_main_thread_body).detach();
  return 0;
}
#endif

ssize_t stockfish_stdin_write(char *data)
{
#ifdef _WIN32
  return _write(PARENT_WRITE_FD, data, static_cast<unsigned int>(strlen(data)));
#else
  return write(PARENT_WRITE_FD, data, strlen(data));
#endif
}

// Closing the write end gives the engine's blocked stdin read an EOF, so it
// ends even when no "quit" can be sent.
void stockfish_close_stdin_write_end()
{
#ifdef _WIN32
  _close(PARENT_WRITE_FD);
#else
  close(PARENT_WRITE_FD);
#endif
}

#ifdef _WIN32
// Windows: non-blocking read so the Dart polling loop can await between
// checks. Returns data, (char*)1 for "nothing yet", or NULL at the end.
char *stockfish_stdout_read_poll()
{
  HANDLE h = (HANDLE)_get_osfhandle(PARENT_READ_FD);
  DWORD bytesAvailable = 0;
  if (!PeekNamedPipe(h, NULL, 0, NULL, &bytesAvailable, NULL))
  {
    return NULL;
  }
  if (bytesAvailable == 0)
  {
    return (char *)1;
  }

  ssize_t count = _read(PARENT_READ_FD, buffer, sizeof(buffer) - 1);
  if (count <= 0)
  {
    return NULL;
  }

  buffer[count] = 0;
  if (strcmp(buffer, QUITOK) == 0)
  {
    return NULL;
  }

  return buffer;
}
#endif

char *stockfish_stdout_read()
{
#ifdef _WIN32
  ssize_t count = _read(PARENT_READ_FD, buffer, sizeof(buffer) - 1);
#else
  ssize_t count = read(PARENT_READ_FD, buffer, sizeof(buffer) - 1);
#endif
  // 0 is EOF: returning "" would make the caller spin at 100% CPU.
  if (count <= 0)
  {
    return NULL;
  }

  buffer[count] = 0;
  if (strcmp(buffer, QUITOK) == 0)
  {
    return NULL;
  }

  return buffer;
}
