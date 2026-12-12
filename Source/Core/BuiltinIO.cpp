#include "BuiltinIO.h"

#include <algorithm>
#include <cctype>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <functional>
#include <mutex>
#include <string>
#include <thread>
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

std::string toLowerAscii(std::string s) {
    std::transform(s.begin(), s.end(), s.begin(), [](unsigned char c) {
        return static_cast<char>(std::tolower(c));
    });
    return s;
}

bool isPathWithinLexicalRoot(const fs::path& rootNorm, const fs::path& candidate) {
    fs::path candNorm = candidate.lexically_normal();
    auto rit = rootNorm.begin();
    auto cit = candNorm.begin();
    for (; rit != rootNorm.end(); ++rit, ++cit) {
        if (cit == candNorm.end() || *rit != *cit) {
            return false;
        }
    }
    return true;
}

bool hasSymlinkParentUnder(const fs::path& destRoot, const fs::path& relPath) {
    std::error_code ec;
    fs::path cur = destRoot;
    fs::path parentRel = relPath.parent_path();
    for (const auto& part : parentRel) {
        if (part.empty() || part == ".") continue;
        cur /= part;
        ec.clear();
        if (fs::is_symlink(cur, ec) && !ec) {
            return true;
        }
    }
    return false;
}

bool isSymlinkTargetSafe(const fs::path& destRootNorm, const fs::path& linkPath,
                         const std::string& rawTarget) {
    if (rawTarget.empty()) return false;
    // Reject absolute symlink targets (POSIX '/' or Windows drive/backslash).
    if (rawTarget[0] == '/' || rawTarget[0] == '\\') return false;
    if (rawTarget.size() >= 2 && std::isalpha(static_cast<unsigned char>(rawTarget[0])) &&
        rawTarget[1] == ':') {
        return false;
    }
    fs::path resolved = (linkPath.parent_path() / fs::path(rawTarget)).lexically_normal();
    return isPathWithinLexicalRoot(destRootNorm, resolved);
}

#ifdef GCPKG_HAVE_LIBCURL
std::once_flag g_curlInitOnce;

void ensureCurlInit() {
    std::call_once(g_curlInitOnce, []() {
        curl_global_init(CURL_GLOBAL_DEFAULT);
    });
}

std::size_t curlWriteFile(void* ptr, std::size_t size, std::size_t nmemb, void* userdata) {
    auto* fp = static_cast<std::FILE*>(userdata);
    return std::fwrite(ptr, size, nmemb, fp);
}
#endif

}  // namespace

bool sha256Bytes(const char* data, std::size_t len, std::string& outHex, std::string& outErr) {
#ifndef GCPKG_HAVE_OPENSSL
    (void)data;
    (void)len;
    (void)outHex;
    outErr = "gcpkg built without builtin OpenSSL sha256 support";
    return false;
#else
    EVP_MD_CTX* ctx = EVP_MD_CTX_new();
    if (!ctx || EVP_DigestInit_ex(ctx, EVP_sha256(), nullptr) != 1) {
        if (ctx) EVP_MD_CTX_free(ctx);
        outErr = "EVP_DigestInit_ex(sha256) failed";
        return false;
    }
    if (len > 0 && data != nullptr) {
        EVP_DigestUpdate(ctx, data, len);
    }
    unsigned char digest[EVP_MAX_MD_SIZE];
    unsigned int dlen = 0;
    EVP_DigestFinal_ex(ctx, digest, &dlen);
    EVP_MD_CTX_free(ctx);

    static const char* kHex = "0123456789abcdef";
    outHex.clear();
    outHex.reserve(dlen * 2);
    for (unsigned int i = 0; i < dlen; ++i) {
        outHex.push_back(kHex[(digest[i] >> 4) & 0xF]);
        outHex.push_back(kHex[digest[i] & 0xF]);
    }
    return true;
#endif
}

bool sha256File(const std::string& path, std::string& outHex, std::string& outErr) {
#ifndef GCPKG_HAVE_OPENSSL
    (void)path;
    (void)outHex;
    outErr = "gcpkg built without builtin OpenSSL sha256 support";
    return false;
#else
    std::FILE* fp = std::fopen(path.c_str(), "rb");
    if (!fp) {
        outErr = "cannot open file for sha256: " + path;
        return false;
    }
    EVP_MD_CTX* ctx = EVP_MD_CTX_new();
    if (!ctx || EVP_DigestInit_ex(ctx, EVP_sha256(), nullptr) != 1) {
        if (ctx) EVP_MD_CTX_free(ctx);
        std::fclose(fp);
        outErr = "EVP_DigestInit_ex(sha256) failed";
        return false;
    }
    unsigned char buf[65536];
    std::size_t n = 0;
    while ((n = std::fread(buf, 1, sizeof(buf), fp)) > 0) {
        EVP_DigestUpdate(ctx, buf, n);
    }
    bool readErr = std::ferror(fp) != 0;
    std::fclose(fp);
    if (readErr) {
        EVP_MD_CTX_free(ctx);
        outErr = "read error during sha256: " + path;
        return false;
    }

    unsigned char digest[EVP_MAX_MD_SIZE];
    unsigned int dlen = 0;
    EVP_DigestFinal_ex(ctx, digest, &dlen);
    EVP_MD_CTX_free(ctx);

    static const char* kHex = "0123456789abcdef";
    outHex.clear();
    outHex.reserve(dlen * 2);
    for (unsigned int i = 0; i < dlen; ++i) {
        outHex.push_back(kHex[(digest[i] >> 4) & 0xF]);
        outHex.push_back(kHex[digest[i] & 0xF]);
    }
    return true;
#endif
}

DownloadResult downloadFile(const std::string& url, const std::string& dest,
                            const DownloadOptions& opts) {
    DownloadResult res;
#ifndef GCPKG_HAVE_LIBCURL
    (void)url;
    (void)dest;
    (void)opts;
    res.ok = false;
    res.error = "gcpkg built without builtin libcurl support";
    return res;
#else
    ensureCurlInit();
    int retries = opts.retries < 1 ? 1 : opts.retries;
    std::error_code ec;
    fs::path destPath(dest);
    if (destPath.has_parent_path()) {
        fs::create_directories(destPath.parent_path(), ec);
    }
    const std::size_t tidHash = std::hash<std::thread::id>{}(std::this_thread::get_id());

    for (int attempt = 1; attempt <= retries; ++attempt) {
        fs::path partPath = destPath;
        partPath += ".part." + std::to_string(tidHash) + "." + std::to_string(attempt);
        fs::remove(partPath, ec);
        std::FILE* fp = std::fopen(partPath.c_str(), "wb");
        if (!fp) {
            res.error = "cannot open output file: " + partPath.string();
            return res;
        }
        CURL* curl = curl_easy_init();
        if (!curl) {
            std::fclose(fp);
            fs::remove(partPath, ec);
            res.error = "curl_easy_init failed";
            return res;
        }
        curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
        curl_easy_setopt(curl, CURLOPT_FAILONERROR, 1L);
        curl_easy_setopt(curl, CURLOPT_NOSIGNAL, 1L);
        curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, opts.connectTimeout);
        curl_easy_setopt(curl, CURLOPT_LOW_SPEED_LIMIT, 1024L);
        curl_easy_setopt(curl, CURLOPT_LOW_SPEED_TIME, 60L);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, curlWriteFile);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, fp);
        curl_easy_setopt(curl, CURLOPT_USERAGENT, "gcpkg/0.2");
        if (!opts.proxy.empty()) {
            curl_easy_setopt(curl, CURLOPT_PROXY, opts.proxy.c_str());
        }
        if (!opts.noproxy.empty()) {
            curl_easy_setopt(curl, CURLOPT_NOPROXY, opts.noproxy.c_str());
        }
        CURLcode ccode = curl_easy_perform(curl);
        long httpCode = 0;
        curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &httpCode);
        curl_easy_cleanup(curl);
        bool flushOk = (std::fclose(fp) == 0);

        res.httpCode = httpCode;
        if (ccode == CURLE_OK && !flushOk) {
            res.error = "disk flush failed for: " + partPath.string();
            fs::remove(partPath, ec);
            if (attempt < retries) {
                std::this_thread::sleep_for(std::chrono::milliseconds(std::min(2000, 200 * attempt)));
            }
            continue;
        }
        if (ccode == CURLE_OK) {
            if (!opts.expectedSha256.empty()) {
                std::string actual, hashErr;
                if (!sha256File(partPath.string(), actual, hashErr)) {
                    res.error = hashErr;
                    fs::remove(partPath, ec);
                    if (attempt < retries) {
                        std::this_thread::sleep_for(std::chrono::milliseconds(std::min(2000, 200 * attempt)));
                    }
                    continue;
                }
                res.sha256 = actual;
                if (toLowerAscii(actual) != toLowerAscii(opts.expectedSha256)) {
                    res.error = "sha256 mismatch: expected " + opts.expectedSha256 + ", got " + actual;
                    fs::remove(partPath, ec);
                    if (attempt < retries) {
                        std::this_thread::sleep_for(std::chrono::milliseconds(std::min(2000, 200 * attempt)));
                    }
                    continue;
                }
            }
            fs::rename(partPath, destPath, ec);
            if (ec) {
                res.error = "rename failed: " + ec.message();
                fs::remove(partPath, ec);
                return res;
            }
            res.ok = true;
            res.error.clear();
            return res;
        }
        res.error = std::string(curl_easy_strerror(ccode)) + " (HTTP " + std::to_string(httpCode) + ")";
        fs::remove(partPath, ec);
        // Do not retry non-transient 4xx responses (except 408 Request Timeout & 429 Too Many Requests).
        if (httpCode >= 400 && httpCode < 500 && httpCode != 408 && httpCode != 429) {
            break;
        }
        if (attempt < retries) {
            std::this_thread::sleep_for(std::chrono::milliseconds(std::min(2000, 200 * attempt)));
        }
    }
    res.ok = false;
    return res;
#endif
}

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

    lua_pushboolean(L, 1);
    lua_setfield(L, -2, "json");
    lua_pushboolean(L, 1);
    lua_setfield(L, -2, "parallel");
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

    if (archive_read_open_filename(a, archivePath, 131072) != ARCHIVE_OK) {
        std::string err = archive_error_string(a) ? archive_error_string(a) : "failed to open archive";
        archive_read_free(a);
        lua_pushboolean(L, 0);
        lua_pushstring(L, err.c_str());
        return 2;
    }

    std::error_code ec;
    fs::create_directories(destDir, ec);
    fs::path destRoot(destDir);
    fs::path destRootNorm = destRoot.lexically_normal();

    struct archive_entry* entry = nullptr;
    lua_Integer count = 0;
    int r = ARCHIVE_OK;
    std::vector<char> ioBuf(65536);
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

        fs::path relPath(rel);
        fs::path target = destRoot / relPath;
        if (!isPathWithinLexicalRoot(destRootNorm, target) ||
            hasSymlinkParentUnder(destRoot, relPath)) {
            std::string err = "unsafe archive path blocked: " + rawStr;
            archive_read_close(a);
            archive_read_free(a);
            lua_pushboolean(L, 0);
            lua_pushstring(L, err.c_str());
            return 2;
        }

        const char* hardTarget = archive_entry_hardlink(entry);
        if (hardTarget && *hardTarget) {
            std::string hardRel = stripLeadingComponents(hardTarget, strip);
            if (hardRel.empty()) {
                archive_read_data_skip(a);
                continue;
            }
            fs::path hardSrc = destRoot / fs::path(hardRel);
            if (!isPathWithinLexicalRoot(destRootNorm, hardSrc) ||
                hasSymlinkParentUnder(destRoot, fs::path(hardRel))) {
                std::string err = "unsafe archive hardlink blocked: " + std::string(hardTarget);
                archive_read_close(a);
                archive_read_free(a);
                lua_pushboolean(L, 0);
                lua_pushstring(L, err.c_str());
                return 2;
            }
            fs::create_directories(target.parent_path(), ec);
            fs::remove(target, ec);
            ec.clear();
            fs::create_hard_link(hardSrc, target, ec);
            if (ec) {
                ec.clear();
                fs::copy_file(hardSrc, target, fs::copy_options::overwrite_existing, ec);
            }
            ++count;
            continue;
        }

        auto ftype = archive_entry_filetype(entry);

        if (ftype == AE_IFDIR) {
            fs::create_directories(target, ec);
            ++count;
        } else if (ftype == AE_IFLNK) {
            const char* linkTarget = archive_entry_symlink(entry);
            if (!linkTarget || !isSymlinkTargetSafe(destRootNorm, target, linkTarget)) {
                std::string err = "unsafe archive symlink blocked: " + rawStr + " -> " +
                                  (linkTarget ? std::string(linkTarget) : "");
                archive_read_close(a);
                archive_read_free(a);
                lua_pushboolean(L, 0);
                lua_pushstring(L, err.c_str());
                return 2;
            }
            fs::create_directories(target.parent_path(), ec);
            fs::remove(target, ec);
            fs::create_symlink(linkTarget, target, ec);
            ++count;
        } else if (ftype == AE_IFREG) {
            fs::create_directories(target.parent_path(), ec);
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
            std::setvbuf(fp, ioBuf.data(), _IOFBF, ioBuf.size());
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
            if (std::fclose(fp) != 0) {
                archive_read_close(a);
                archive_read_free(a);
                lua_pushboolean(L, 0);
                lua_pushstring(L, ("flush failed: " + target.string()).c_str());
                return 2;
            }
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
    const char* url = luaL_checkstring(L, 1);
    const char* dest = luaL_checkstring(L, 2);

    DownloadOptions opts;
    if (lua_istable(L, 3)) {
        lua_getfield(L, 3, "proxy");
        if (lua_isstring(L, -1)) opts.proxy = lua_tostring(L, -1);
        lua_pop(L, 1);

        lua_getfield(L, 3, "noproxy");
        if (lua_isstring(L, -1)) opts.noproxy = lua_tostring(L, -1);
        lua_pop(L, 1);

        lua_getfield(L, 3, "connect_timeout");
        if (lua_isinteger(L, -1)) opts.connectTimeout = static_cast<long>(lua_tointeger(L, -1));
        lua_pop(L, 1);

        lua_getfield(L, 3, "retries");
        if (lua_isinteger(L, -1)) opts.retries = static_cast<int>(lua_tointeger(L, -1));
        lua_pop(L, 1);

        lua_getfield(L, 3, "sha256");
        if (lua_isstring(L, -1)) opts.expectedSha256 = lua_tostring(L, -1);
        lua_pop(L, 1);
    }

    DownloadResult res = downloadFile(url, dest, opts);
    if (res.ok) {
        lua_pushboolean(L, 1);
        lua_pushinteger(L, res.httpCode);
        return 2;
    }
    lua_pushboolean(L, 0);
    lua_pushstring(L, res.error.c_str());
    return 2;
}

int l_builtin_sha256(lua_State* L) {
    const char* path = luaL_checkstring(L, 1);
    std::string hex, err;
    if (!sha256File(path, hex, err)) {
        lua_pushnil(L);
        lua_pushstring(L, err.c_str());
        return 2;
    }
    lua_pushlstring(L, hex.data(), hex.size());
    return 1;
}

int l_builtin_sha256_str(lua_State* L) {
    std::size_t len = 0;
    const char* data = luaL_checklstring(L, 1, &len);
    std::string hex, err;
    if (!sha256Bytes(data, len, hex, err)) {
        lua_pushnil(L);
        lua_pushstring(L, err.c_str());
        return 2;
    }
    lua_pushlstring(L, hex.data(), hex.size());
    return 1;
}

}  // namespace gcpkg
