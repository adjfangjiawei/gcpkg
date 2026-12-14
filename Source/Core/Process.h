#pragma once

#include <cstdint>
#include <map>
#include <string>
#include <vector>

namespace gcpkg {

struct ProcessLimits {
    int64_t memory_mb = 0;    // 0 = unlimited (RLIMIT_AS / JOB_OBJECT_LIMIT_PROCESS_MEMORY)
    int64_t cpu_seconds = 0;  // 0 = unlimited (RLIMIT_CPU / JOB_OBJECT_LIMIT_PROCESS_TIME)
    int64_t max_fds = 0;      // 0 = unlimited (RLIMIT_NOFILE)
    int64_t max_pids = 0;     // 0 = unlimited (RLIMIT_NPROC / JOB_OBJECT_LIMIT_ACTIVE_PROCESS)
};

struct ExecOptions {
    std::vector<std::string> argv;
    std::string cwd;
    std::map<std::string, std::string> env;  // environment variables to set
    std::string log;                         // stdout+stderr appended to this file
    bool quiet = false;                      // discard output when no log is given
    bool capture = false;                    // capture stdout (and stderr)
    bool merge_stderr = false;               // merge stderr into stdout when capturing
    bool clean_env = false;                  // when true, do NOT inherit host environ
    bool pipe_stdin = false;                 // for spawnChannel: create writable stdin pipe
    bool pipe_stdout = false;                // for spawnChannel: create readable stdout pipe
    bool pipe_stderr = false;                // for spawnChannel: create readable stderr pipe
    bool pipe_ctrl = false;                  // for spawnChannel: dedicated isolated control FD pair (streams 3/4)
    ProcessLimits limits;                    // optional OS resource quotas (Boundary #69)
};

struct ExecResult {
    int code = -1;
    std::string out;
    std::string err;
};

struct ChannelHandle {
    int64_t id = -1;        // opaque process/channel handle id
    int64_t pid = -1;       // OS process id
    bool has_stdin = false;
    bool has_stdout = false;
    bool has_stderr = false;
    bool has_ctrl = false;
};

// Thread-safe, fork-safe argv-based process execution:
//   - never goes through a shell (no command injection),
//   - supports `clean_env = true` (zero host environ leak, empty PATH = 0 dirs),
//   - captures stdout and stderr separately (never discards stderr on capture),
//   - works natively on both POSIX and Windows (#ifdef _WIN32).
ExecResult execute(const ExecOptions& options);

// Background process & generic byte-stream channel lifecycle (own process group / JobObject).
int64_t spawnBackground(const ExecOptions& options);
ChannelHandle spawnChannel(const ExecOptions& options);

// Non-blocking byte-stream I/O on channel handles (`stream`: 1=stdout, 2=stderr, 3=ctrl_out).
// Returns: >0 bytes read, 0 = would block (still open), -1 = EOF/closed.
int readChannel(int64_t handleId, int stream, std::string& outBuf, std::size_t maxBytes);
bool writeChannel(int64_t handleId, const char* data, std::size_t len, std::size_t& written, int stream = 0);
void closeChannelStream(int64_t handleId, int stream);  // 0=stdin, 1=stdout, 2=stderr, 3=ctrl_out, 4=ctrl_in
// Wait up to timeoutMs for any of the given channel handle IDs to have readable stdout/stderr/ctrl_out.
// When `includeStdin` is true, also monitors parent stdin without mutating POSIX STDIN_FILENO flags.
std::vector<int64_t> pollChannels(const std::vector<int64_t>& handleIds, int timeoutMs,
                                  bool includeStdin = false, bool* outStdinReady = nullptr);

// Child-side dedicated control channel I/O (active when spawned with `pipe_ctrl = true`).
bool hasCtrlChannel();
int readCtrl(std::string& outBuf, std::size_t maxBytes);
bool writeCtrl(const char* data, std::size_t len);
bool pollCtrl(int timeoutMs);

// Minimal OS stdin primitives (Boundary #81, zero PTY/terminal emulation):
//   - `stdinIsTty`: POSIX `isatty(STDIN_FILENO)` / Win32 `GetConsoleMode`.
//   - `readStdin`: non-blocking read of currently available parent stdin bytes.
//     Returns >0 bytes read, 0 = would block (still open), -1 = EOF/closed.
bool stdinIsTty();
int readStdin(std::string& outBuf, std::size_t maxBytes);

bool pollProcess(int64_t handleOrPid, bool& running, int& exitCode);
bool isPidAlive(int64_t pid);
int64_t getPidStartTime(int64_t pid);
int stopProcess(int64_t handleOrPid, int timeoutMs);

// Cross-platform OS advisory file locks (POSIX flock / Windows LockFileEx).
int64_t lockFile(const std::string& path, bool exclusive, bool blocking);
void unlockFile(int64_t lockId);

// Shared atomic SIGINT/SIGTERM interrupt state across Engine and Process.
bool isInterrupted();
void setInterrupted(bool v);

}  // namespace gcpkg
