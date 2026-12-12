#pragma once

#include <lua.hpp>
#include <string>

namespace gcpkg {

struct DownloadOptions {
    std::string proxy;
    std::string noproxy;
    long connectTimeout = 20;
    int retries = 5;
    std::string expectedSha256;
};

struct DownloadResult {
    bool ok = false;
    long httpCode = 0;
    std::string error;
    std::string sha256;
};

// Thread-safe C++ primitives (reused by both single calls and parallel_download).
DownloadResult downloadFile(const std::string& url, const std::string& dest,
                            const DownloadOptions& opts);
bool sha256File(const std::string& path, std::string& outHex, std::string& outErr);
bool sha256Bytes(const char* data, std::size_t len, std::string& outHex, std::string& outErr);

// Builtin in-process bootstrap primitives compiled directly into the gcpkg binary
// so first-time bootstrap never relies on host OS `tar`, `unzip`, `curl`, or `sha256sum`.
int l_builtin_extract(lua_State* L);
int l_builtin_download(lua_State* L);
int l_builtin_sha256(lua_State* L);
int l_builtin_sha256_str(lua_State* L);
int l_builtin_capabilities(lua_State* L);

}  // namespace gcpkg
