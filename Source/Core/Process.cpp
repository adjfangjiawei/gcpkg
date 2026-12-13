#include "Process.h"

#include <fcntl.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

#include <cerrno>
#include <chrono>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <thread>
#include <unordered_map>

extern char** environ;

namespace gcpkg {

namespace {

std::mutex g_envMutex;

void closeFd(int fd) {
    if (fd >= 0) {
        ::close(fd);
    }
}

void writeAllStderr(const char* msg) {
    if (!msg) return;
    std::size_t len = std::strlen(msg);
    std::size_t off = 0;
    while (off < len) {
        ssize_t n = ::write(STDERR_FILENO, msg + off, len - off);
        if (n < 0) {
            if (errno == EINTR) continue;
            break;
        }
        if (n == 0) break;
        off += static_cast<std::size_t>(n);
    }
}

bool retryDup2(int oldfd, int newfd) {
    if (oldfd == newfd) {
        ::fcntl(newfd, F_SETFD, 0);
        return true;
    }
    while (::dup2(oldfd, newfd) < 0) {
        if (errno != EINTR) return false;
    }
    return true;
}

// Snapshot process environ under lock and overlay `overrides` BEFORE fork().
std::vector<std::string> buildMergedEnv(const std::map<std::string, std::string>& overrides,
                                        std::string& outPath) {
    std::unordered_map<std::string, std::string> merged;
    {
        std::lock_guard<std::mutex> lock(g_envMutex);
        if (environ) {
            for (char** ep = environ; *ep != nullptr; ++ep) {
                const char* entry = *ep;
                const char* eq = std::strchr(entry, '=');
                if (eq && eq > entry) {
                    merged.emplace(std::string(entry, static_cast<std::size_t>(eq - entry)),
                                   std::string(eq + 1));
                }
            }
        }
    }
    for (const auto& [k, v] : overrides) {
        merged[k] = v;
    }
    auto pit = merged.find("PATH");
    if (pit != merged.end()) {
        outPath = pit->second;
    } else {
        outPath = "/usr/local/bin:/usr/bin:/bin";
    }
    std::vector<std::string> result;
    result.reserve(merged.size());
    for (const auto& [k, v] : merged) {
        std::string item;
        item.reserve(k.size() + 1 + v.size());
        item += k;
        item.push_back('=');
        item += v;
        result.push_back(std::move(item));
    }
    return result;
}

bool isExecutableFile(const std::string& p) {
    struct stat st {};
    if (::stat(p.c_str(), &st) != 0) return false;
    if (!S_ISREG(st.st_mode)) return false;
    return ::access(p.c_str(), X_OK) == 0;
}

// Resolve `prog` against `pathEnv` BEFORE fork() so child can call async-signal-safe execve().
std::string resolveProgram(const std::string& prog, const std::string& pathEnv,
                           const std::string& cwd) {
    if (prog.empty()) return "";
    if (prog.find('/') != std::string::npos) {
        if (prog[0] != '/' && !cwd.empty()) {
            // Relative to child cwd; let execve resolve after chdir.
            return prog;
        }
        return prog;
    }
    std::size_t start = 0;
    while (start <= pathEnv.size()) {
        std::size_t pos = pathEnv.find(':', start);
        std::string dir = pathEnv.substr(
            start, pos == std::string::npos ? std::string::npos : pos - start);
        if (dir.empty()) dir = ".";
        if (dir == "." && !cwd.empty()) {
            std::string checkPath = cwd;
            if (checkPath.back() != '/') checkPath.push_back('/');
            checkPath += prog;
            if (isExecutableFile(checkPath)) {
                return "./" + prog;
            }
        } else {
            std::string cand = dir;
            if (cand.back() != '/') cand.push_back('/');
            cand += prog;
            if (isExecutableFile(cand)) {
                return cand;
            }
        }
        if (pos == std::string::npos) break;
        start = pos + 1;
    }
    return prog;  // let execve fail with ENOENT
}

bool createCloexecPipe(int pipefd[2]) {
#if defined(__linux__)
    return ::pipe2(pipefd, O_CLOEXEC) == 0;
#else
    if (::pipe(pipefd) != 0) return false;
    ::fcntl(pipefd[0], F_SETFD, FD_CLOEXEC);
    ::fcntl(pipefd[1], F_SETFD, FD_CLOEXEC);
    return true;
#endif
}

}  // namespace

ExecResult execute(const ExecOptions& o) {
    ExecResult result;
    if (o.argv.empty()) {
        result.code = 127;
        return result;
    }

    // Prepare ALL heap allocations (envp, argv, resolved program, error prefix)
    // strictly BEFORE fork() so multi-threaded callers never deadlock in child.
    std::string pathEnv;
    std::vector<std::string> envStrings = buildMergedEnv(o.env, pathEnv);
    std::vector<char*> envp;
    envp.reserve(envStrings.size() + 1);
    for (auto& s : envStrings) {
        envp.push_back(const_cast<char*>(s.c_str()));
    }
    envp.push_back(nullptr);

    std::string resolvedProg = resolveProgram(o.argv[0], pathEnv, o.cwd);

    std::vector<char*> av;
    av.reserve(o.argv.size() + 1);
    for (const auto& arg : o.argv) {
        av.push_back(const_cast<char*>(arg.c_str()));
    }
    av.push_back(nullptr);

    const char* cwdStr = o.cwd.empty() ? nullptr : o.cwd.c_str();
    const char* logStr = o.log.empty() ? nullptr : o.log.c_str();
    const char* progStr = resolvedProg.c_str();

    std::string chdirErr = "gcpkg: chdir failed: " + o.cwd + "\n";
    std::string logErr = "gcpkg: cannot open log file: " + o.log + "\n";
    std::string execErr = "gcpkg: cannot execute '" + o.argv[0] + "'\n";

    int pipefd[2] = {-1, -1};
    if (o.capture && !createCloexecPipe(pipefd)) {
        result.code = 125;
        return result;
    }

    pid_t pid = ::fork();
    if (pid < 0) {
        closeFd(pipefd[0]);
        closeFd(pipefd[1]);
        result.code = 125;
        return result;
    }

    if (pid == 0) {
        // Strictly async-signal-safe code only!
        if (pipefd[0] >= 0) ::close(pipefd[0]);

        if (cwdStr && ::chdir(cwdStr) != 0) {
            writeAllStderr(chdirErr.c_str());
            _exit(126);
        }

        if (o.capture) {
            retryDup2(pipefd[1], STDOUT_FILENO);
            if (pipefd[1] != STDOUT_FILENO && pipefd[1] != STDERR_FILENO) ::close(pipefd[1]);
            int devnull = ::open("/dev/null", O_WRONLY);
            if (devnull >= 0) {
                retryDup2(devnull, STDERR_FILENO);
                if (devnull != STDOUT_FILENO && devnull != STDERR_FILENO) ::close(devnull);
            }
        } else if (logStr) {
            int fd = ::open(logStr, O_WRONLY | O_CREAT | O_APPEND, 0644);
            if (fd < 0) {
                writeAllStderr(logErr.c_str());
                _exit(126);
            }
            retryDup2(fd, STDOUT_FILENO);
            retryDup2(fd, STDERR_FILENO);
            if (fd != STDOUT_FILENO && fd != STDERR_FILENO) ::close(fd);
        } else if (o.quiet) {
            int devnull = ::open("/dev/null", O_WRONLY);
            if (devnull >= 0) {
                retryDup2(devnull, STDOUT_FILENO);
                retryDup2(devnull, STDERR_FILENO);
                if (devnull != STDOUT_FILENO && devnull != STDERR_FILENO) ::close(devnull);
            }
        }

        ::execve(progStr, av.data(), envp.data());
        writeAllStderr(execErr.c_str());
        _exit(127);
    }

    closeFd(pipefd[1]);
    if (o.capture) {
        char buffer[8192];
        ssize_t n;
        while ((n = ::read(pipefd[0], buffer, sizeof(buffer))) != 0) {
            if (n > 0) {
                result.out.append(buffer, static_cast<std::size_t>(n));
            } else if (errno != EINTR) {
                break;
            }
        }
        closeFd(pipefd[0]);
    }

    int status = 0;
    pid_t w = -1;
    while ((w = ::waitpid(pid, &status, 0)) < 0 && errno == EINTR) {
    }
    if (w < 0) {
        result.code = 124;
    } else if (WIFEXITED(status)) {
        result.code = WEXITSTATUS(status);
    } else if (WIFSIGNALED(status)) {
        result.code = 128 + WTERMSIG(status);
    } else {
        result.code = 124;
    }
    return result;
}

int64_t spawnBackground(const ExecOptions& o) {
    if (o.argv.empty()) return -1;
    std::string pathEnv;
    std::vector<std::string> envStrings = buildMergedEnv(o.env, pathEnv);

    std::vector<char*> envp;
    envp.reserve(envStrings.size() + 1);
    for (const auto& s : envStrings) envp.push_back(const_cast<char*>(s.c_str()));
    envp.push_back(nullptr);

    std::string resolvedProg = resolveProgram(o.argv[0], pathEnv, o.cwd);
    std::vector<char*> av;
    av.reserve(o.argv.size() + 1);
    for (const auto& arg : o.argv) av.push_back(const_cast<char*>(arg.c_str()));
    av.push_back(nullptr);

    const char* cwdStr = o.cwd.empty() ? nullptr : o.cwd.c_str();
    const char* logStr = o.log.empty() ? nullptr : o.log.c_str();
    const char* progStr = resolvedProg.c_str();

    std::string chdirErr = "gcpkg: chdir failed: " + o.cwd + "\n";
    std::string logErr = "gcpkg: cannot open log file: " + o.log + "\n";
    std::string execErr = "gcpkg: cannot execute '" + o.argv[0] + "'\n";

    pid_t pid = ::fork();
    if (pid < 0) return -1;
    if (pid == 0) {
        if (cwdStr && ::chdir(cwdStr) != 0) {
            writeAllStderr(chdirErr.c_str());
            _exit(126);
        }
        if (logStr) {
            int fd = ::open(logStr, O_WRONLY | O_CREAT | O_APPEND, 0644);
            if (fd < 0) {
                writeAllStderr(logErr.c_str());
                _exit(126);
            }
            retryDup2(fd, STDOUT_FILENO);
            retryDup2(fd, STDERR_FILENO);
            if (fd != STDOUT_FILENO && fd != STDERR_FILENO) ::close(fd);
        } else if (o.quiet) {
            int devnull = ::open("/dev/null", O_WRONLY);
            if (devnull >= 0) {
                retryDup2(devnull, STDOUT_FILENO);
                retryDup2(devnull, STDERR_FILENO);
                if (devnull != STDOUT_FILENO && devnull != STDERR_FILENO) ::close(devnull);
            }
        }
        ::execve(progStr, av.data(), envp.data());
        writeAllStderr(execErr.c_str());
        _exit(127);
    }
    return static_cast<int64_t>(pid);
}

bool pollProcess(int64_t pidVal, bool& running, int& exitCode) {
    running = false;
    exitCode = 0;
    if (pidVal <= 0) return false;
    int status = 0;
    pid_t w = ::waitpid(static_cast<pid_t>(pidVal), &status, WNOHANG);
    if (w == 0) {
        running = true;
        return true;
    }
    if (w < 0) {
        exitCode = -1;
        return false;
    }
    if (WIFEXITED(status)) exitCode = WEXITSTATUS(status);
    else if (WIFSIGNALED(status)) exitCode = 128 + WTERMSIG(status);
    else exitCode = 124;
    return true;
}

int stopProcess(int64_t pidVal, int timeoutMs) {
    if (pidVal <= 0) return 0;
    pid_t pid = static_cast<pid_t>(pidVal);
    bool running = false;
    int code = 0;
    if (pollProcess(pidVal, running, code) && !running) {
        return code;
    }
    ::kill(pid, SIGTERM);
    int waited = 0;
    const int step = 20;
    while (waited < timeoutMs) {
        std::this_thread::sleep_for(std::chrono::milliseconds(step));
        waited += step;
        if (pollProcess(pidVal, running, code) && !running) {
            return code;
        }
    }
    ::kill(pid, SIGKILL);
    int status = 0;
    pid_t w = -1;
    while ((w = ::waitpid(pid, &status, 0)) < 0 && errno == EINTR) {}
    if (w < 0) return 124;
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    if (WIFSIGNALED(status)) return 128 + WTERMSIG(status);
    return 124;
}

}  // namespace gcpkg
