#include "BuiltinIO.h"

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <string>
#include <vector>

#if defined(__unix__) || defined(__APPLE__)
#include <fnmatch.h>
#include <sys/stat.h>
#endif

#ifdef GCPKG_HAVE_LIBARCHIVE
#include <archive.h>
#include <archive_entry.h>
#endif

#ifdef GCPKG_HAVE_LIBCURL
#include <curl/curl.h>
#endif

#ifdef GCPKG_HAVE_OPENSSL
#include <openssl/evp.h>
#endif

namespace fs = std::filesystem;

namespace gcpkg {

namespace {

std::string stripLeadingComponents(const std::string& rawPath, int strip) {
    // Normalize slashes and drop leading "./" or "/"
    std::string p;
    p.reserve(rawPath.size());
    for (char ch : rawPath) {
        p.push_back(ch == '\\' ? '/' : ch);
    }
    std::vector<std::string> parts;
    std::size_t i = 0;
    while (i < p.size()) {
        while (i < p.size() && p[i] == '/') ++i;
        if (i >= p.size()) break;
        std::size_t j = p.find('/', i);
        std::string seg = p.substr(i, j == std::string::npos ? std::string::npos : j - i);
        if (seg != "." && !seg.empty()) {
            if (seg == "..") {
                return "";  // reject path traversal
            }
            parts.push_back(std::move(seg));
        }
        if (j == std::string::npos) break;
        i = j + 1;
    }
    if (static_cast<int>(parts.size()) <= strip) {
        return "";
    }
    std::string out;
    for (std::size_t k = static_cast<std::size_t>(strip); k < parts.size(); ++k) {
        if (!out.empty()) out.push_back('/');
        out += parts[k];
    }
    return out;
}

bool matchesAnyPattern(const std::string& relPath, const std::vector<std::string>& pats) {
    if (pats.empty()) return true;
#if defined(__unix__) || defined(__APPLE__)
    for (const auto& pat : pats) {
        if (::fnmatch(pat.c_str(), relPath.c_str(), 0) == 0) {
            return true;
        }
    }
    return false;
#else
    (void)relPath;
    return true;
#endif
}

#ifdef GCPKG_HAVE_LIBCURL
std::size_t curlWriteFile(void* ptr, std::size_t size, std::size_t nmemb, void* userdata) {
    auto* fp = static_cast<std::FILE*>(userdata);
    return std::fwrite(ptr, size, nmemb, fp);
}
#endif

}  // namespace

int l_builtin_capabilities(lua_State* L) {
    lua_newtable(L);
#ifdef GCPKG_HAVE_LIBARCHIVE
    lua_pushboolean(L, 1);
#else
    lua_pushboolean(L, 0);
#endif
    lua_setfield(L, -2, "archive");

#ifdef GCPKG_HAVE_LIBCURL
    lua_pushboolean(L, 1);
#else
    lua_pushboolean(L, 0);
#endif
    lua_setfield(L, -2, "http");

#ifdef GCPKG_HAVE_OPENSSL
    lua_pushboolean(L, 1);
#else
    lua_pushboolean(L, 0);
#endif
    lua_setfield(L, -2, "sha256");
    return 1;
}

int l_builtin_extract(lua_State* L) {
#ifndef GCPKG_HAVE_LIBARCHIVE
    lua_pushboolean(L, 0);
    lua_pushliteral(L, "gcpkg built without builtin libarchive support");
    return 2;
#else
    const char* archivePath = luaL_checkstring(L, 1);
    const char* destDir = luaL_checkstring(L, 2);
    int strip = static_cast<int>(luaL_optinteger(L, 3, 1));
    if (strip < 0) strip = 0;

    std::vector<std::string> patterns;
    if (lua_istable(L, 4)) {
        lua_Integer n = static_cast<lua_Integer>(lua_rawlen(L, 4));
        for (lua_Integer i = 1; i <= n; ++i) {
            lua_rawgeti(L, 4, i);
            if (lua_isstring(L, -1)) {
                patterns.emplace_back(lua_tostring(L, -1));
            }
            lua_pop(L, 1);
        }
    }

    struct archive* a = archive_read_new();
    archive_read_support_filter_all(a);
    archive_read_support_format_all(a);

    if (archive_read_open_filename(a, archivePath, 65536) != ARCHIVE_OK) {
        std::string err = archive_error_string(a) ? archive_error_string(a) : "failed to open archive";
        archive_read_free(a);
        lua_pushboolean(L, 0);
        lua_pushstring(L, err.c_str());
        return 2;
    }

    std::error_code ec;
    fs::create_directories(destDir, ec);
    fs::path destRoot(destDir);

    struct archive_entry* entry = nullptr;
    lua_Integer count = 0;
    int r = ARCHIVE_OK;
    while ((r = archive_read_next_header(a, &entry)) == ARCHIVE_OK) {
        const char* raw = archive_entry_pathname(entry);
        if (!raw) {
            archive_read_data_skip(a);
            continue;
        }
        std::string rawStr(raw);
        if (!patterns.empty() && !matchesAnyPattern(rawStr, patterns)) {
            std::string strippedCheck = stripLeadingComponents(rawStr, strip);
            if (strippedCheck.empty() || !matchesAnyPattern(strippedCheck, patterns)) {
                archive_read_data_skip(a);
                continue;
            }
        }
        std::string rel = stripLeadingComponents(rawStr, strip);
        if (rel.empty()) {
            archive_read_data_skip(a);
            continue;
        }

        fs::path target = destRoot / fs::path(rel);
        auto ftype = archive_entry_filetype(entry);

        if (ftype == AE_IFDIR) {
            fs::create_directories(target, ec);
            ++count;
        } else if (ftype == AE_IFLNK) {
            fs::create_directories(target.parent_path(), ec);
            fs::remove(target, ec);
            const char* linkTarget = archive_entry_symlink(entry);
            if (linkTarget) {
                fs::create_symlink(linkTarget, target, ec);
            }
            ++count;
        } else if (ftype == AE_IFREG) {
            fs::create_directories(target.parent_path(), ec);
            // If a symlink or stale file already exists at target, replace cleanly.
            if (fs::is_symlink(target, ec)) {
                fs::remove(target, ec);
            }
            std::FILE* fp = std::fopen(target.c_str(), "wb");
            if (!fp) {
                std::string err = "cannot create file: " + target.string();
                archive_read_close(a);
                archive_read_free(a);
                lua_pushboolean(L, 0);
                lua_pushstring(L, err.c_str());
                return 2;
            }
            const void* buff = nullptr;
            std::size_t size = 0;
            la_int64_t offset = 0;
            while (true) {
                int dr = archive_read_data_block(a, &buff, &size, &offset);
                if (dr == ARCHIVE_EOF) break;
                if (dr != ARCHIVE_OK) {
                    std::string err = archive_error_string(a) ? archive_error_string(a) : "archive read error";
                    std::fclose(fp);
                    archive_read_close(a);
                    archive_read_free(a);
                    lua_pushboolean(L, 0);
                    lua_pushstring(L, err.c_str());
                    return 2;
                }
                if (size > 0 && std::fwrite(buff, 1, size, fp) != size) {
                    std::fclose(fp);
                    archive_read_close(a);
                    archive_read_free(a);
                    lua_pushboolean(L, 0);
                    lua_pushstring(L, ("write failed: " + target.string()).c_str());
                    return 2;
                }
            }
            std::fclose(fp);
#if defined(__unix__) || defined(__APPLE__)
            auto perm = archive_entry_perm(entry);
            if ((perm & 0111) != 0) {
                ::chmod(target.c_str(), 0755);
            }
#endif
            ++count;
        } else {
            archive_read_data_skip(a);
        }
    }

    if (r != ARCHIVE_EOF) {
        std::string err = archive_error_string(a) ? archive_error_string(a) : "archive stream truncated";
        archive_read_close(a);
        archive_read_free(a);
        lua_pushboolean(L, 0);
        lua_pushstring(L, err.c_str());
        return 2;
    }

    archive_read_close(a);
    archive_read_free(a);
    lua_pushboolean(L, 1);
    lua_pushinteger(L, count);
    return 2;
#endif
}

int l_builtin_download(lua_State* L) {
#ifndef GCPKG_HAVE_LIBCURL
    lua_pushboolean(L, 0);
    lua_pushliteral(L, "gcpkg built without builtin libcurl support");
    return 2;
#else
    const char* url = luaL_checkstring(L, 1);
    const char* dest = luaL_checkstring(L, 2);

    std::string proxy;
    std::string noproxy;
    long connectTimeout = 20;
    int retries = 5;
    if (lua_istable(L, 3)) {
        lua_getfield(L, 3, "proxy");
        if (lua_isstring(L, -1)) proxy = lua_tostring(L, -1);
        lua_pop(L, 1);

        lua_getfield(L, 3, "noproxy");
        if (lua_isstring(L, -1)) noproxy = lua_tostring(L, -1);
        lua_pop(L, 1);

        lua_getfield(L, 3, "connect_timeout");
        if (lua_isinteger(L, -1)) connectTimeout = static_cast<long>(lua_tointeger(L, -1));
        lua_pop(L, 1);

        lua_getfield(L, 3, "retries");
        if (lua_isinteger(L, -1)) retries = static_cast<int>(lua_tointeger(L, -1));
        lua_pop(L, 1);
    }
    if (retries < 1) retries = 1;

    std::error_code ec;
    fs::path destPath(dest);
    if (destPath.has_parent_path()) {
        fs::create_directories(destPath.parent_path(), ec);
    }
    fs::path partPath = destPath;
    partPath += ".part";

    static bool curlInitialized = []() {
        curl_global_init(CURL_GLOBAL_DEFAULT);
        return true;
    }();
    (void)curlInitialized;

    std::string lastErr;
    for (int attempt = 1; attempt <= retries; ++attempt) {
        fs::remove(partPath, ec);
        std::FILE* fp = std::fopen(partPath.c_str(), "wb");
        if (!fp) {
            lua_pushboolean(L, 0);
            lua_pushstring(L, ("cannot open output file: " + partPath.string()).c_str());
            return 2;
        }
        CURL* curl = curl_easy_init();
        if (!curl) {
            std::fclose(fp);
            lua_pushboolean(L, 0);
            lua_pushliteral(L, "curl_easy_init failed");
            return 2;
        }
        curl_easy_setopt(curl, CURLOPT_URL, url);
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
        curl_easy_setopt(curl, CURLOPT_FAILONERROR, 1L);
        curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, connectTimeout);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, curlWriteFile);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, fp);
        curl_easy_setopt(curl, CURLOPT_USERAGENT, "gcpkg/0.2");
        if (!proxy.empty()) {
            curl_easy_setopt(curl, CURLOPT_PROXY, proxy.c_str());
        }
        if (!noproxy.empty()) {
            curl_easy_setopt(curl, CURLOPT_NOPROXY, noproxy.c_str());
        }
        CURLcode res = curl_easy_perform(curl);
        long httpCode = 0;
        curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &httpCode);
        curl_easy_cleanup(curl);
        std::fclose(fp);

        if (res == CURLE_OK) {
            fs::rename(partPath, destPath, ec);
            if (ec) {
                lua_pushboolean(L, 0);
                lua_pushstring(L, ("rename failed: " + ec.message()).c_str());
                return 2;
            }
            lua_pushboolean(L, 1);
            lua_pushinteger(L, httpCode);
            return 2;
        }
        lastErr = std::string(curl_easy_strerror(res)) + " (HTTP " + std::to_string(httpCode) + ")";
        fs::remove(partPath, ec);
    }

    lua_pushboolean(L, 0);
    lua_pushstring(L, lastErr.c_str());
    return 2;
#endif
}

int l_builtin_sha256(lua_State* L) {
#ifndef GCPKG_HAVE_OPENSSL
    lua_pushnil(L);
    lua_pushliteral(L, "gcpkg built without builtin OpenSSL sha256 support");
    return 2;
#else
    const char* path = luaL_checkstring(L, 1);
    std::FILE* fp = std::fopen(path, "rb");
    if (!fp) {
        lua_pushnil(L);
        lua_pushstring(L, ("cannot open file for sha256: " + std::string(path)).c_str());
        return 2;
    }
    EVP_MD_CTX* ctx = EVP_MD_CTX_new();
    if (!ctx || EVP_DigestInit_ex(ctx, EVP_sha256(), nullptr) != 1) {
        if (ctx) EVP_MD_CTX_free(ctx);
        std::fclose(fp);
        lua_pushnil(L);
        lua_pushliteral(L, "EVP_DigestInit_ex(sha256) failed");
        return 2;
    }
    unsigned char buf[65536];
    std::size_t n = 0;
    while ((n = std::fread(buf, 1, sizeof(buf), fp)) > 0) {
        EVP_DigestUpdate(ctx, buf, n);
    }
    std::fclose(fp);

    unsigned char digest[EVP_MAX_MD_SIZE];
    unsigned int dlen = 0;
    EVP_DigestFinal_ex(ctx, digest, &dlen);
    EVP_MD_CTX_free(ctx);

    static const char* kHex = "0123456789abcdef";
    std::string hex;
    hex.reserve(dlen * 2);
    for (unsigned int i = 0; i < dlen; ++i) {
        hex.push_back(kHex[(digest[i] >> 4) & 0xF]);
        hex.push_back(kHex[digest[i] & 0xF]);
    }
    lua_pushlstring(L, hex.data(), hex.size());
    return 1;
#endif
}

}  // namespace gcpkg
