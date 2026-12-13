// gcpkg-intercept: hardened cross-platform CC/CXX compiler interceptor (Boundaries #56, #60, #75).
//
// Improvements over legacy Source/Intercept/InterceptMain.cpp:
//   1. Removed from C++ microkernel — owned strictly by `plugins/toolchain/compdb`.
//   2. ZERO hardcoded `"clang"` fallback: exits 127 if `GCPKG_CC_REAL` / `GCPKG_CXX_REAL` is unset!
//   3. Strict HOSTCC / CC_FOR_BUILD isolation: when invoked with `GCPKG_INTERCEPT_ROLE=host`
//      or argv[0] basename starting with `host-`, uses `GCPKG_HOST_CC_REAL`/`GCPKG_HOST_CXX_REAL`
//      and NEVER injects target `GCPKG_COMPILER_FLAGS`!
//   4. Full native Windows (`_WIN32`) support via `CreateProcessW` + `LockFileEx` + `_getcwd`.
#ifdef _WIN32
#  ifndef WIN32_LEAN_AND_MEAN
#    define WIN32_LEAN_AND_MEAN
#  endif
#  include <windows.h>
#  include <direct.h>
#else
#  include <fcntl.h>
#  include <sys/file.h>
#  include <sys/stat.h>
#  include <unistd.h>
#endif

#include <cctype>
#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

namespace {

std::string jsonQuote(const std::string& s) {
    std::string out;
    out.reserve(s.size() + 8);
    out.push_back('"');
    char buf[8];
    for (unsigned char ch : s) {
        switch (ch) {
            case '"': out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default:
                if (ch < 0x20) {
                    std::snprintf(buf, sizeof(buf), "\\u%04x", ch);
                    out += buf;
                } else {
                    out.push_back(static_cast<char>(ch));
                }
        }
    }
    out.push_back('"');
    return out;
}

std::vector<std::string> splitFlags(const std::string& text) {
    std::vector<std::string> out;
    std::string current;
    char quote = 0;
    for (std::size_t i = 0; i < text.size(); ++i) {
        char ch = text[i];
        if (quote) {
            if (quote == '"' && ch == '\\' && i + 1 < text.size()) {
                current.push_back(text[++i]);
            } else if (ch == quote) {
                quote = 0;
            } else {
                current.push_back(ch);
            }
        } else if (ch == '\\' && i + 1 < text.size()) {
            current.push_back(text[++i]);
        } else if (ch == '\'' || ch == '"') {
            quote = ch;
        } else if (std::isspace(static_cast<unsigned char>(ch))) {
            if (!current.empty()) {
                out.push_back(std::move(current));
                current.clear();
            }
        } else {
            current.push_back(ch);
        }
    }
    if (!current.empty()) out.push_back(std::move(current));
    return out;
}

bool isTwoTokenFlag(const std::string& flag) {
    return flag == "-target" || flag == "--target" || flag == "-isysroot" ||
           flag == "--sysroot" || flag == "-B" || flag == "-gcc-toolchain" ||
           flag == "-isystem" || flag == "-iquote" || flag == "-iframework" ||
           flag == "-x";
}

bool hasFlagPair(const std::vector<std::string>& userArgs, const std::string& k,
                 const std::string& v) {
    for (std::size_t i = 0; i + 1 < userArgs.size(); ++i) {
        if (userArgs[i] == k && userArgs[i + 1] == v) return true;
    }
    return false;
}

bool hasFlagSingle(const std::vector<std::string>& userArgs, const std::string& flag) {
    for (const auto& a : userArgs) {
        if (a == flag) return true;
    }
    return false;
}

bool isCxxName(const std::string& base) {
    for (const char* needle : {"c++", "cxx", "g++", "clang++", "clang-cl"}) {
        if (base.find(needle) != std::string::npos) return true;
    }
    return false;
}

std::string getCwdStr() {
    char buf[4096];
#ifdef _WIN32
    if (_getcwd(buf, sizeof(buf))) return std::string(buf);
#else
    if (::getcwd(buf, sizeof(buf))) return std::string(buf);
#endif
    return ".";
}

void appendLogLine(const char* logPath, const std::string& line) {
#ifdef _WIN32
    HANDLE h = CreateFileA(logPath, FILE_APPEND_DATA, FILE_SHARE_READ | FILE_SHARE_WRITE,
                           nullptr, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) return;
    OVERLAPPED ov;
    std::memset(&ov, 0, sizeof(ov));
    LockFileEx(h, LOCKFILE_EXCLUSIVE_LOCK, 0, MAXDWORD, MAXDWORD, &ov);
    DWORD written = 0;
    WriteFile(h, line.data(), static_cast<DWORD>(line.size()), &written, nullptr);
    UnlockFileEx(h, 0, MAXDWORD, MAXDWORD, &ov);
    CloseHandle(h);
#else
    int fd = ::open(logPath, O_WRONLY | O_CREAT | O_APPEND, 0644);
    if (fd < 0) return;
    while (::flock(fd, LOCK_EX) < 0 && errno == EINTR) {}
    std::size_t written = 0;
    while (written < line.size()) {
        ssize_t n = ::write(fd, line.data() + written, line.size() - written);
        if (n < 0) {
            if (errno == EINTR) continue;
            break;
        }
        if (n == 0) break;
        written += static_cast<std::size_t>(n);
    }
    while (::flock(fd, LOCK_UN) < 0 && errno == EINTR) {}
    ::close(fd);
#endif
}

#ifdef _WIN32
std::wstring utf8ToWide(const std::string& s) {
    if (s.empty()) return L"";
    int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), nullptr, 0);
    std::wstring w(static_cast<std::size_t>(n), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), w.data(), n);
    return w;
}

std::wstring quoteWinArg(const std::wstring& a) {
    if (!a.empty() && a.find_first_of(L" \t\n\v\"") == std::wstring::npos) return a;
    std::wstring out = L"\"";
    for (std::size_t i = 0; i < a.size(); ++i) {
        std::size_t bs = 0;
        while (i < a.size() && a[i] == L'\\') { ++bs; ++i; }
        if (i == a.size()) {
            out.append(bs * 2, L'\\');
            break;
        } else if (a[i] == L'"') {
            out.append(bs * 2 + 1, L'\\');
            out.push_back(L'"');
        } else {
            out.append(bs, L'\\');
            out.push_back(a[i]);
        }
    }
    out.push_back(L'"');
    return out;
}
#endif

}  // namespace

int main(int argc, char** argv) {
    const char* modeEnv = std::getenv("GCPKG_INTERCEPT_MODE");
    const char* roleEnv = std::getenv("GCPKG_INTERCEPT_ROLE");
    std::string base = (argc > 0 && argv[0]) ? argv[0] : "cc";
    std::size_t slash = base.find_last_of("/\\");
    if (slash != std::string::npos) base = base.substr(slash + 1);

    bool isHostRole = (roleEnv && std::strcmp(roleEnv, "host") == 0) ||
                      (base.rfind("host-", 0) == 0);
    bool cxx = modeEnv ? (std::strcmp(modeEnv, "cxx") == 0) : isCxxName(base);

    const char* realVar = isHostRole
        ? (cxx ? "GCPKG_HOST_CXX_REAL" : "GCPKG_HOST_CC_REAL")
        : (cxx ? "GCPKG_CXX_REAL" : "GCPKG_CC_REAL");
    const char* real = std::getenv(realVar);
    if (!real || !*real) {
        // Boundary #60: ZERO hardcoded `"clang"` fallback!
        std::fprintf(stderr, "gcpkg-intercept: %s is not set (refusing implicit host compiler fallback)\n", realVar);
        return 127;
    }

    std::vector<std::string> realCmd = splitFlags(real);
    if (realCmd.empty()) {
        std::fprintf(stderr, "gcpkg-intercept: %s is empty\n", realVar);
        return 127;
    }

    std::vector<std::string> userArgs;
    userArgs.reserve(argc > 1 ? static_cast<std::size_t>(argc - 1) : 0);
    for (int i = 1; i < argc; ++i) userArgs.emplace_back(argv[i] ? argv[i] : "");

    std::vector<std::string> args;
    args.reserve(realCmd.size() + userArgs.size() + 16);
    for (auto& tok : realCmd) args.push_back(std::move(tok));

    // Boundary #60: ONLY inject target `GCPKG_COMPILER_FLAGS` for target invocations, NEVER HOSTCC!
    if (!isHostRole) {
        const char* extra = std::getenv("GCPKG_COMPILER_FLAGS");
        if (extra && *extra) {
            std::vector<std::string> extraFlags = splitFlags(extra);
            for (std::size_t i = 0; i < extraFlags.size(); ++i) {
                if (isTwoTokenFlag(extraFlags[i]) && i + 1 < extraFlags.size()) {
                    if (!hasFlagPair(userArgs, extraFlags[i], extraFlags[i + 1])) {
                        args.push_back(extraFlags[i]);
                        args.push_back(extraFlags[i + 1]);
                    }
                    ++i;
                } else if (!hasFlagSingle(userArgs, extraFlags[i])) {
                    args.push_back(extraFlags[i]);
                }
            }
        }
    }
    for (auto& a : userArgs) args.push_back(std::move(a));

    const char* logPath = std::getenv("GCPKG_INTERCEPT_LOG");
    if (logPath && *logPath) {
        const char* tag = std::getenv("GCPKG_INTERCEPT_TAG");
        std::string line = "{\"directory\":" + jsonQuote(getCwdStr()) + ",\"arguments\":[";
        for (std::size_t i = 0; i < args.size(); ++i) {
            if (i) line.push_back(',');
            line += jsonQuote(args[i]);
        }
        line += "],\"role\":" + jsonQuote(isHostRole ? "host" : "target")
              + ",\"tag\":" + jsonQuote(tag ? tag : "") + "}\n";
        appendLogLine(logPath, line);
    }

#ifdef _WIN32
    std::wstring cmdLine;
    for (std::size_t i = 0; i < args.size(); ++i) {
        if (i) cmdLine.push_back(L' ');
        cmdLine += quoteWinArg(utf8ToWide(args[i]));
    }
    std::wstring appW = utf8ToWide(args[0]);
    STARTUPINFOW si;
    PROCESS_INFORMATION pi;
    std::memset(&si, 0, sizeof(si));
    std::memset(&pi, 0, sizeof(pi));
    si.cb = sizeof(si);
    std::vector<wchar_t> cmdBuf(cmdLine.begin(), cmdLine.end());
    cmdBuf.push_back(L'\0');
    if (!CreateProcessW(appW.c_str(), cmdBuf.data(), nullptr, nullptr, TRUE, 0, nullptr, nullptr, &si, &pi)) {
        std::fprintf(stderr, "gcpkg-intercept: CreateProcessW failed for '%s' (err=%lu)\n",
                     args[0].c_str(), static_cast<unsigned long>(GetLastError()));
        return 127;
    }
    WaitForSingleObject(pi.hProcess, INFINITE);
    DWORD exitCode = 127;
    GetExitCodeProcess(pi.hProcess, &exitCode);
    CloseHandle(pi.hProcess);
    CloseHandle(pi.hThread);
    return static_cast<int>(exitCode);
#else
    std::vector<char*> av;
    av.reserve(args.size() + 1);
    for (auto& a : args) av.push_back(const_cast<char*>(a.c_str()));
    av.push_back(nullptr);
    ::execv(args[0].c_str(), av.data());
    std::fprintf(stderr, "gcpkg-intercept: cannot exec '%s': %s\n", args[0].c_str(), std::strerror(errno));
    return 127;
#endif
}
