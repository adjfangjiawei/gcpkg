// gcpkg-intercept: a transparent CC/CXX wrapper.
//
// Build systems are used completely unmodified: we only put this binary in
// $CC / $CXX (via symlinks named `cc` and `c++`). Every compiler invocation is
// appended to a JSONL log (directory + full argv) and then passed through to
// the real compiler. gcpkg later turns those lines into a clangd-compatible
// compile_commands.json, including entries for dependency source files.
#include <fcntl.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>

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
        if (base.find(needle) != std::string::npos) {
            return true;
        }
    }
    return false;
}

}  // namespace

int main(int argc, char** argv) {
    const char* modeEnv = std::getenv("GCPKG_INTERCEPT_MODE");
    std::string base = (argc > 0 && argv[0]) ? argv[0] : "cc";
    std::size_t slash = base.find_last_of("/\\");
    if (slash != std::string::npos) {
        base = base.substr(slash + 1);
    }
    bool cxx = modeEnv ? (std::strcmp(modeEnv, "cxx") == 0) : isCxxName(base);

    const char* real = std::getenv(cxx ? "GCPKG_CXX_REAL" : "GCPKG_CC_REAL");
    if (!real || !*real) {
        real = cxx ? "clang++" : "clang";
    }

    std::vector<std::string> realCmd = splitFlags(real);
    if (realCmd.empty()) {
        realCmd.emplace_back(cxx ? "clang++" : "clang");
    }

    std::vector<std::string> userArgs;
    userArgs.reserve(argc > 1 ? static_cast<std::size_t>(argc - 1) : 0);
    for (int i = 1; i < argc; ++i) {
        userArgs.emplace_back(argv[i] ? argv[i] : "");
    }

    std::vector<std::string> args;
    args.reserve(realCmd.size() + userArgs.size() + 16);
    for (auto& tok : realCmd) {
        args.push_back(std::move(tok));
    }

    // Cross/ABI flags travel in a dedicated variable so CMake/Meson/Makefile CFLAGS
    // cannot make us lose --target/--sysroot. Build in O(N) and treat 2-token flags
    // (like `-target aarch64-linux-gnu`) as atomic pairs.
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
            } else {
                if (!hasFlagSingle(userArgs, extraFlags[i])) {
                    args.push_back(extraFlags[i]);
                }
            }
        }
    }
    for (auto& a : userArgs) {
        args.push_back(std::move(a));
    }

    const char* log = std::getenv("GCPKG_INTERCEPT_LOG");
    if (log && *log) {
        char cwd[4096];
        if (!::getcwd(cwd, sizeof(cwd))) {
            std::strcpy(cwd, ".");
        }
        const char* tag = std::getenv("GCPKG_INTERCEPT_TAG");
        std::string line = "{\"directory\":" + jsonQuote(cwd) + ",\"arguments\":[";
        for (std::size_t i = 0; i < args.size(); ++i) {
            if (i) line.push_back(',');
            line += jsonQuote(args[i]);
        }
        line += "],\"tag\":" + jsonQuote(tag ? tag : "") + "}\n";

        int fd = ::open(log, O_WRONLY | O_CREAT | O_APPEND, 0644);
        if (fd >= 0) {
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
        }
    }

    std::vector<char*> av;
    av.reserve(args.size() + 1);
    for (auto& a : args) {
        av.push_back(const_cast<char*>(a.c_str()));
    }
    av.push_back(nullptr);
    ::execvp(args[0].c_str(), av.data());
    std::fprintf(stderr, "gcpkg-intercept: cannot exec '%s': %s\n", args[0].c_str(), std::strerror(errno));
    return 127;
}
