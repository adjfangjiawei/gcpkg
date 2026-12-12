#pragma once

#include <map>
#include <string>
#include <vector>

namespace gcpkg {

struct ExecOptions {
    std::vector<std::string> argv;
    std::string cwd;
    std::map<std::string, std::string> env;  // merged over the inherited environment
    std::string log;                         // stdout+stderr appended to this file
    bool quiet = false;                      // discard output when no log is given
    bool capture = false;                    // capture stdout into ExecResult::out
};

struct ExecResult {
    int code = -1;
    std::string out;
};

// Thread-safe, fork-safe argv-based process execution:
//   - never goes through a shell (no command injection),
//   - builds merged envp + resolves executable BEFORE fork() (zero heap alloc /
//     setenv calls in the forked child, safe under multi-threaded Lua VMs),
//   - uses O_CLOEXEC pipes so concurrent child processes never leak pipe FDs.
ExecResult execute(const ExecOptions& options);

}  // namespace gcpkg
