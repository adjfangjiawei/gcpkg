#include "PluginABI.h"
#include <archive.h>
#include <archive_entry.h>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <ctime>
#include <filesystem>
#include <fstream>
#include <string>
#include <vector>
#ifdef _WIN32
#include <windows.h>
#else
#include <fcntl.h>
#include <sys/stat.h>
#endif

namespace fs = std::filesystem;

static const gcpkg_plugin_api_t* g_api = nullptr;

static bool api_is_interrupted(const gcpkg_plugin_api_t* api) {
    if (!api || api->abi_minor < 1) return false;
    if (api->struct_size < offsetof(gcpkg_plugin_api_t, is_interrupted) + sizeof(api->is_interrupted)) {
        return false;
    }
    return api->is_interrupted && api->is_interrupted() != 0;
}

/* Deterministic mtime normalization: 2020-01-01T00:00:00Z (epoch 1577836800). */
static void set_deterministic_mtime(const fs::path& p) {
#ifdef _WIN32
    /* 1577836800 seconds since 1970 + 11644473600 seconds between 1601 and 1970 = 13222310400s */
    const uint64_t ticks = 13222310400ULL * 10000000ULL;
    FILETIME ft;
    ft.dwLowDateTime = (DWORD)(ticks & 0xFFFFFFFFULL);
    ft.dwHighDateTime = (DWORD)(ticks >> 32);
    HANDLE h = CreateFileW(p.c_str(), FILE_WRITE_ATTRIBUTES,
                           FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                           nullptr, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, nullptr);
    if (h != INVALID_HANDLE_VALUE) {
        SetFileTime(h, nullptr, &ft, &ft);
        CloseHandle(h);
    }
#else
    struct timespec ts[2];
    ts[0].tv_sec = 1577836800;
    ts[0].tv_nsec = 0;
    ts[1].tv_sec = 1577836800;
    ts[1].tv_nsec = 0;
    (void)utimensat(AT_FDCWD, p.c_str(), ts, AT_SYMLINK_NOFOLLOW);
#endif
}

/* Boundary #56: O(N*M) cross-platform iterative glob matcher (no exponential backtracking). */
static bool glob_match(const char* pat, const char* str) {
    const char* star = nullptr;
    const char* starStr = nullptr;
    while (*str) {
        if (*pat == '*') {
            while (*pat == '*') ++pat;
            star = pat;
            starStr = str;
        } else if (*pat == '?' || *pat == *str) {
            ++pat;
            ++str;
        } else if (star) {
            pat = star;
            str = ++starStr;
        } else {
            return false;
        }
    }
    while (*pat == '*') ++pat;
    return *pat == '\0';
}

static bool matches_any_pattern(const std::string& path, const std::vector<std::string>& patterns) {
    if (patterns.empty()) return true;
    for (const auto& pat : patterns) {
        if (glob_match(pat.c_str(), path.c_str())) return true;
        if (path.size() >= pat.size() && path.compare(0, pat.size(), pat) == 0 &&
            (path.size() == pat.size() || path[pat.size()] == '/')) {
            return true;
        }
    }
    return false;
}

static bool is_safe_relpath(const std::string& p) {
    if (p.empty() || p[0] == '/' || p[0] == '\\') return false;
    if (p.size() >= 2 && p[1] == ':') return false;
    size_t i = 0;
    while (i < p.size()) {
        size_t j = p.find_first_of("/\\", i);
        std::string seg = (j == std::string::npos) ? p.substr(i) : p.substr(i, j - i);
        if (seg == "..") return false;
        if (j == std::string::npos) break;
        i = j + 1;
    }
    return true;
}

static bool is_inside_root(const fs::path& candidate, const std::string& rootStr) {
    std::error_code ec;
    fs::path canon = fs::weakly_canonical(candidate, ec);
    if (ec) return false;
    std::string cStr = canon.string();
    if (cStr == rootStr) return true;
    if (cStr.size() > rootStr.size() && cStr.compare(0, rootStr.size(), rootStr) == 0) {
        char sep = cStr[rootStr.size()];
        return sep == '/' || sep == '\\';
    }
    return false;
}

static std::string normalize_archive_path(const std::string& raw) {
    std::string norm = raw;
    for (char& c : norm) if (c == '\\') c = '/';
    while (norm.size() >= 2 && norm[0] == '.' && norm[1] == '/') norm.erase(0, 2);
    return norm;
}

static std::string strip_components(const std::string& norm, int stripN) {
    std::string out = norm;
    for (int s = 0; s < stripN; ++s) {
        size_t pos = out.find('/');
        if (pos == std::string::npos) return "";
        out.erase(0, pos + 1);
    }
    return out;
}

static bool account_copy_quota(const fs::path& src, uint64_t& totalFiles, uint64_t& totalBytes,
                               uint64_t maxFiles, uint64_t maxBytes) {
    std::error_code ec;
    if (fs::is_regular_file(src, ec)) {
        uint64_t sz = (uint64_t)fs::file_size(src, ec);
        if (ec) sz = 0;
        if (++totalFiles > maxFiles) return false;
        if (totalBytes > maxBytes || sz > maxBytes - totalBytes) return false;
        totalBytes += sz;
        return true;
    }
    if (fs::is_directory(src, ec)) {
        for (const auto& it : fs::recursive_directory_iterator(src, ec)) {
            if (ec) break;
            if (++totalFiles > maxFiles) return false;
            if (it.is_regular_file(ec)) {
                uint64_t sz = (uint64_t)it.file_size(ec);
                if (ec) sz = 0;
                if (totalBytes > maxBytes || sz > maxBytes - totalBytes) return false;
                totalBytes += sz;
            }
        }
    }
    return true;
}

static int do_extract(gcpkg_lua_state* L) {
    const gcpkg_plugin_api_t* api = g_api;
    if (!api) return 0;

    const char* archivePath = api->checklstring(L, 1, nullptr);
    const char* destDir = api->checklstring(L, 2, nullptr);
    int stripN = 1;
    uint64_t maxBytes = 4ULL * 1024ULL * 1024ULL * 1024ULL; /* 4 GiB default bomb quota */
    uint64_t maxFiles = 200000ULL;
    std::vector<std::string> patterns;

    if (api->gettop(L) >= 3 && api->type(L, 3) == 3) {
        stripN = (int)api->tointeger(L, 3);
    }
    if (api->gettop(L) >= 4 && api->type(L, 4) == 5 /* LUA_TTABLE */) {
        api->getfield(L, 4, "max_bytes");
        if (api->type(L, -1) == 3) maxBytes = (uint64_t)api->tointeger(L, -1);
        api->settop(L, -2);

        api->getfield(L, 4, "max_files");
        if (api->type(L, -1) == 3) maxFiles = (uint64_t)api->tointeger(L, -1);
        api->settop(L, -2);

        api->getfield(L, 4, "extract_paths");
        if (api->type(L, -1) == 5) {
            for (int64_t i = 1;; ++i) {
                api->rawgeti(L, -1, i);
                if (api->type(L, -1) != 4) { api->settop(L, -2); break; }
                const char* p = api->tolstring(L, -1, nullptr);
                if (p && p[0]) patterns.emplace_back(p);
                api->settop(L, -2);
            }
        }
        api->settop(L, -2);
    }

    struct archive* a = archive_read_new();
    archive_read_support_filter_all(a);
    archive_read_support_format_all(a);
    if (archive_read_open_filename(a, archivePath, 65536) != ARCHIVE_OK) {
        std::string err = archive_error_string(a) ? archive_error_string(a) : "open failed";
        archive_read_free(a);
        return api->raise_error(L, ("libarchive open failed: " + err).c_str());
    }

    std::error_code ec;
    fs::create_directories(destDir, ec);
    fs::path root = fs::weakly_canonical(destDir, ec);
    std::string rootStr = root.string();

    uint64_t totalBytes = 0;
    uint64_t totalFiles = 0;
    std::vector<std::pair<fs::path, std::string>> deferredSymlinks;
    std::vector<std::pair<fs::path, fs::path>> deferredHardlinks;

    struct archive_entry* entry = nullptr;
    int hdrRc = ARCHIVE_OK;
    while ((hdrRc = archive_read_next_header(a, &entry)) == ARCHIVE_OK || hdrRc == ARCHIVE_WARN) {
        if (api_is_interrupted(api)) {
            archive_read_free(a);
            return api->raise_error(L, "libarchive extract interrupted");
        }
        const char* rawPath = archive_entry_pathname(entry);
        if (!rawPath) { archive_read_data_skip(a); continue; }

        std::string rawNorm = normalize_archive_path(rawPath);
        if (rawNorm.empty() || rawNorm == ".") { archive_read_data_skip(a); continue; }
        /* Validate archive path BEFORE stripping components so `../foo` or `/etc/passwd` cannot bypass checks. */
        if (!is_safe_relpath(rawNorm)) {
            archive_read_free(a);
            return api->raise_error(L, ("extract blocked: unsafe archive path '" + rawNorm + "'").c_str());
        }

        std::string rel = strip_components(rawNorm, stripN);
        if (rel.empty() || rel == ".") { archive_read_data_skip(a); continue; }
        if (!is_safe_relpath(rel)) {
            archive_read_free(a);
            return api->raise_error(L, ("extract blocked: unsafe archive path '" + rel + "'").c_str());
        }
        if (!matches_any_pattern(rel, patterns) && !matches_any_pattern(rawNorm, patterns)) {
            archive_read_data_skip(a);
            continue;
        }
        if (++totalFiles > maxFiles) {
            archive_read_free(a);
            return api->raise_error(L, "extract blocked: archive exceeds max_files quota (zip-bomb protection)");
        }

        fs::path outPath = root / fs::path(rel);
        fs::path parentDir = outPath.parent_path();
        if (!is_inside_root(parentDir, rootStr)) {
            archive_read_free(a);
            return api->raise_error(L, ("extract blocked: symlink parent escape for '" + rel + "'").c_str());
        }

        const char* hardlinkRaw = archive_entry_hardlink(entry);
        unsigned int ftype = (unsigned int)archive_entry_filetype(entry);
        if (hardlinkRaw && hardlinkRaw[0]) {
            std::string hlNorm = normalize_archive_path(hardlinkRaw);
            if (!is_safe_relpath(hlNorm)) {
                archive_read_free(a);
                return api->raise_error(L, ("extract blocked: unsafe hardlink target '" + hlNorm + "'").c_str());
            }
            std::string hlRel = strip_components(hlNorm, stripN);
            if (hlRel.empty() || !is_safe_relpath(hlRel)) {
                archive_read_free(a);
                return api->raise_error(L, ("extract blocked: unsafe hardlink target '" + hlRel + "'").c_str());
            }
            fs::path targetPath = root / fs::path(hlRel);
            if (!is_inside_root(targetPath, rootStr)) {
                archive_read_free(a);
                return api->raise_error(L, ("extract blocked: hardlink target escapes destination root: '" +
                                            rel + "' -> '" + hlRel + "'").c_str());
            }
            fs::create_directories(parentDir, ec);
            fs::remove(outPath, ec);
            fs::create_hard_link(targetPath, outPath, ec);
            if (ec) {
                deferredHardlinks.emplace_back(outPath, targetPath);
            }
            archive_read_data_skip(a);
        } else if (ftype == AE_IFDIR) {
            fs::create_directories(outPath, ec);
            if (!is_inside_root(outPath, rootStr)) {
                archive_read_free(a);
                return api->raise_error(L, ("extract blocked: directory escape for '" + rel + "'").c_str());
            }
        } else if (ftype == AE_IFLNK) {
            const char* target = archive_entry_symlink(entry);
            if (target && target[0]) {
                /* Boundary #57: Block symlink targets escaping extraction root on ALL platforms! */
                fs::path targetPath(target);
                fs::path resolvedTarget = targetPath.is_absolute()
                    ? targetPath
                    : (parentDir / targetPath);
                if (!is_inside_root(resolvedTarget, rootStr)) {
                    archive_read_free(a);
                    return api->raise_error(
                        L, ("extract blocked: symlink target escapes destination root: '" +
                            rel + "' -> '" + std::string(target) + "'").c_str());
                }
                fs::create_directories(parentDir, ec);
                fs::remove(outPath, ec);
                fs::create_symlink(target, outPath, ec);
                if (ec) {
                    /* Boundary #56: Windows non-admin symlink -> deferred copy fallback */
                    deferredSymlinks.emplace_back(outPath, target);
                }
            }
        } else if (ftype == AE_IFREG) {
            fs::create_directories(parentDir, ec);
            /* Unlink any pre-existing symlink at outPath before writing to prevent write-through escape. */
            if (fs::is_symlink(outPath, ec)) {
                fs::remove(outPath, ec);
            }
            std::ofstream ofs(outPath, std::ios::binary | std::ios::trunc);
            if (!ofs) {
                archive_read_free(a);
                return api->raise_error(L, ("libarchive cannot write " + outPath.string()).c_str());
            }
            const void* buf = nullptr;
            size_t sz = 0;
            la_int64_t off = 0;
            uint64_t curPos = 0;
            uint64_t fileMaxEnd = 0;
            int dataRc = ARCHIVE_OK;
            while ((dataRc = archive_read_data_block(a, &buf, &sz, &off)) == ARCHIVE_OK || dataRc == ARCHIVE_WARN) {
                if (api_is_interrupted(api)) {
                    ofs.close();
                    archive_read_free(a);
                    return api->raise_error(L, "libarchive extract interrupted");
                }
                if (off < 0) {
                    ofs.close();
                    archive_read_free(a);
                    return api->raise_error(L, "libarchive corrupt archive: negative block offset");
                }
                uint64_t uoff = (uint64_t)off;
                if (uoff > UINT64_MAX - (uint64_t)sz) {
                    ofs.close();
                    archive_read_free(a);
                    return api->raise_error(L, "extract blocked: integer overflow in archive block offset");
                }
                uint64_t endPos = uoff + (uint64_t)sz;
                uint64_t delta = (endPos > fileMaxEnd) ? (endPos - fileMaxEnd) : 0;
                if (delta > maxBytes - totalBytes) {
                    ofs.close();
                    archive_read_free(a);
                    return api->raise_error(L, "extract blocked: archive exceeds max_bytes quota (zip-bomb protection)");
                }
                totalBytes += delta;
                if (uoff != curPos) {
                    /* Preserve sparse file holes accurately instead of collapsing them! */
                    ofs.seekp((std::streamoff)uoff, std::ios::beg);
                    if (!ofs.good()) {
                        ofs.close();
                        archive_read_free(a);
                        return api->raise_error(L, ("libarchive seek failed on " + outPath.string()).c_str());
                    }
                }
                if (sz > 0) {
                    ofs.write((const char*)buf, (std::streamsize)sz);
                    if (!ofs.good()) {
                        ofs.close();
                        archive_read_free(a);
                        return api->raise_error(L, ("libarchive write I/O failed on " + outPath.string()).c_str());
                    }
                }
                curPos = endPos;
                if (endPos > fileMaxEnd) fileMaxEnd = endPos;
            }
            /* Preserve trailing sparse hole when archive entry declares a larger logical size. */
            if (dataRc == ARCHIVE_EOF && archive_entry_size_is_set(entry)) {
                la_int64_t declaredSz = archive_entry_size(entry);
                if (declaredSz > 0 && (uint64_t)declaredSz > fileMaxEnd) {
                    uint64_t tailDelta = (uint64_t)declaredSz - fileMaxEnd;
                    if (tailDelta > maxBytes - totalBytes) {
                        ofs.close();
                        archive_read_free(a);
                        return api->raise_error(L, "extract blocked: sparse file exceeds max_bytes quota");
                    }
                    totalBytes += tailDelta;
                    ofs.seekp((std::streamoff)(declaredSz - 1), std::ios::beg);
                    char zero = 0;
                    ofs.write(&zero, 1);
                }
            }
            ofs.flush();
            bool okWrite = ofs.good();
            ofs.close();
            if (!okWrite || ofs.fail()) {
                archive_read_free(a);
                return api->raise_error(L, ("libarchive write close failed on " + outPath.string()).c_str());
            }
            if (dataRc != ARCHIVE_EOF) {
                std::string err = archive_error_string(a) ? archive_error_string(a) : "corrupt archive data";
                archive_read_free(a);
                return api->raise_error(L, ("libarchive read error: " + err).c_str());
            }
#ifndef _WIN32
            /* Normalize regular file permissions deterministically (0755 if exec bit set, else 0644). */
            mode_t perm = archive_entry_perm(entry);
            fs::perms normPerms = (perm & 0111)
                ? (fs::perms::owner_all | fs::perms::group_read | fs::perms::group_exec |
                   fs::perms::others_read | fs::perms::others_exec)
                : (fs::perms::owner_read | fs::perms::owner_write |
                   fs::perms::group_read | fs::perms::others_read);
            fs::permissions(outPath, normPerms, fs::perm_options::replace, ec);
#endif
            set_deterministic_mtime(outPath);
        } else {
            /* Reject/skip special device nodes, FIFOs, sockets safely. */
            archive_read_data_skip(a);
        }
    }

    if (hdrRc != ARCHIVE_EOF) {
        std::string err = archive_error_string(a) ? archive_error_string(a) : "corrupt archive header";
        archive_read_free(a);
        return api->raise_error(L, ("libarchive header error: " + err).c_str());
    }

    archive_read_free(a);

    /* Resolve deferred hardlinks (e.g., forward references or cross-fs fallback) strictly inside root */
    for (const auto& pair : deferredHardlinks) {
        if (is_inside_root(pair.second, rootStr) && fs::exists(pair.second, ec)) {
            fs::remove(pair.first, ec);
            fs::create_hard_link(pair.second, pair.first, ec);
            if (ec) {
                if (!account_copy_quota(pair.second, totalFiles, totalBytes, maxFiles, maxBytes)) {
                    return api->raise_error(L, "extract blocked: deferred hardlink copy exceeds quota");
                }
                fs::copy_file(pair.second, pair.first, fs::copy_options::overwrite_existing, ec);
                set_deterministic_mtime(pair.first);
            }
        }
    }

    /* Resolve Windows non-admin deferred symlinks via quota-checked copy strictly inside root */
    for (const auto& pair : deferredSymlinks) {
        fs::path targetAbs = fs::weakly_canonical(pair.first.parent_path() / pair.second, ec);
        if (!ec && is_inside_root(targetAbs, rootStr) && fs::exists(targetAbs, ec)) {
            if (!account_copy_quota(targetAbs, totalFiles, totalBytes, maxFiles, maxBytes)) {
                return api->raise_error(L, "extract blocked: deferred symlink copy exceeds zip-bomb quota");
            }
            fs::copy(targetAbs, pair.first,
                     fs::copy_options::recursive | fs::copy_options::overwrite_existing, ec);
        }
    }

    api->pushboolean(L, 1);
    return 1;
}

static bool probe_filter(int (*fn)(struct archive*)) {
    struct archive* a = archive_read_new();
    if (!a) return false;
    int rc = fn(a);
    archive_read_free(a);
    return (rc == ARCHIVE_OK);
}

static bool probe_format(int (*fn)(struct archive*)) {
    struct archive* a = archive_read_new();
    if (!a) return false;
    int rc = fn(a);
    archive_read_free(a);
    return (rc == ARCHIVE_OK);
}

/* Runtime capability probe for VerifiedProvides (§7.2 #5). */
static int do_capabilities(gcpkg_lua_state* L) {
    const gcpkg_plugin_api_t* api = g_api;
    if (!api) return 0;

    api->createtable(L, 0, 3);
    const char* ver = archive_version_string();
    api->pushstring(L, ver ? ver : "unknown");
    api->setfield(L, -2, "version");

    api->createtable(L, 0, 5);
    api->pushboolean(L, probe_format(archive_read_support_format_tar) ? 1 : 0);
    api->setfield(L, -2, "tar");
    api->pushboolean(L, probe_format(archive_read_support_format_zip) ? 1 : 0);
    api->setfield(L, -2, "zip");
    api->pushboolean(L, probe_format(archive_read_support_format_7zip) ? 1 : 0);
    api->setfield(L, -2, "7z");
    api->pushboolean(L, probe_format(archive_read_support_format_cpio) ? 1 : 0);
    api->setfield(L, -2, "cpio");
    api->pushboolean(L, probe_format(archive_read_support_format_ar) ? 1 : 0);
    api->setfield(L, -2, "ar");
    api->setfield(L, -2, "formats");

    api->createtable(L, 0, 5);
    api->pushboolean(L, probe_filter(archive_read_support_filter_gzip) ? 1 : 0);
    api->setfield(L, -2, "gz");
    api->pushboolean(L, probe_filter(archive_read_support_filter_bzip2) ? 1 : 0);
    api->setfield(L, -2, "bz2");
    api->pushboolean(L, probe_filter(archive_read_support_filter_xz) ? 1 : 0);
    api->setfield(L, -2, "xz");
    api->pushboolean(L, probe_filter(archive_read_support_filter_zstd) ? 1 : 0);
    api->setfield(L, -2, "zstd");
    api->pushboolean(L, probe_filter(archive_read_support_filter_lz4) ? 1 : 0);
    api->setfield(L, -2, "lz4");
    api->setfield(L, -2, "filters");
    return 1;
}

extern "C" int gcpkg_plugin_entry(const gcpkg_plugin_api_t* api, gcpkg_lua_state* L) {
    const size_t minV1Size = offsetof(gcpkg_plugin_api_t, raise_error) + sizeof(api->raise_error);
    if (!api || api->abi_version != GCPKG_PLUGIN_ABI_MAJOR || api->struct_size < minV1Size) {
        return 0;
    }
    g_api = api;
    api->createtable(L, 0, 3);
    api->pushcclosure(L, do_extract, 0);
    api->setfield(L, -2, "extract");
    api->pushcclosure(L, do_capabilities, 0);
    api->setfield(L, -2, "capabilities");
    api->pushstring(L, "libarchive");
    api->setfield(L, -2, "name");
    return 1;
}
