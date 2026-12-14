-- Unified Lightweight Atomic Build Engine for `ports/libarchive/*` (Redline 6 / §7.3).
-- Architecture (ZERO upstream root CMakeLists.txt, ZERO vendored xxhash.c / blake2*_ref.c, ZERO filter-misc/format-misc/giant core):
--   L0 `ports/libarchive/config`        : pure-platform `config.h` (from `platform_macros.yaml` + `build/cmake/config.h.in`) + public/internal headers
--   L1 6 Base atoms                     : `base`, `entry`, `acl`, `disk`, `io`, `cryptor` (-> openssl/crypto)
--   L1 13 Per-filter atoms              : `filter-{gzip,bzip2,xz,zstd,lz4,compress,lzop,lrzip,grzip,uu,b64,rpm,program}`
--                                         (`filter-lz4` bridges `__archive_xxhash` to `ports/xxhash--cyan4973/xxh32` + `ports/lz4/liblz4`, ZERO vendored xxhash.c!)
--   L1 21 Per-format atoms              : `format-{tar,zip,7zip,cpio,ar,iso9660,rar,rar5,xar,cab,lha,mtree,warc,raw,empty,shar,v7tar,gnutar,pax,ustar,filter-by-ext}`
--                                         (`format-rar5` links `ports/libb2--blake2/blake2sp`, ZERO vendored archive_blake2*_ref.c!)
--   L2 Thin assembly `ports/libarchive/lib` : compiles ONLY 6 tiny dispatcher glue files (patched per enabled filters/formats)
--                                         and thin-assembles all enabled atom `.a` archives (ZERO atom C recompilation!)
--   L2 Shared frontend `ports/libarchive/fe`: `libarchive_fe/{err,line_reader,passphrase}.c` shared by all 4 CLIs
--   L3 4 CLIs                           : `bsdtar`, `bsdcat`, `bsdcpio`, `bsdunzip` (-> `fe` + `lib`)
--   Root `ports/libarchive`             : zero-rebuild umbrella meta port
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local SOURCE_MAP = {
    -- Explicitly excluded vendored third-party implementations (Redline 6 / §7.0.1 Criterion 3)
    ["xxhash.c"]                                   = "_excluded",
    ["archive_blake2s_ref.c"]                      = "_excluded",
    ["archive_blake2sp_ref.c"]                     = "_excluded",
    -- base
    ["archive_check_magic.c"]                      = "base",
    ["archive_cmdline.c"]                          = "base",
    ["archive_getdate.c"]                          = "base",
    ["archive_match.c"]                            = "base",
    ["archive_options.c"]                          = "base",
    ["archive_pack_dev.c"]                         = "base",
    ["archive_pathmatch.c"]                        = "base",
    ["archive_ppmd7.c"]                            = "base",
    ["archive_ppmd8.c"]                            = "base",
    ["archive_rb.c"]                               = "base",
    ["archive_string.c"]                           = "base",
    ["archive_string_sprintf.c"]                   = "base",
    ["archive_util.c"]                             = "base",
    ["archive_version_details.c"]                  = "base",
    ["archive_virtual.c"]                          = "base",
    ["archive_windows.c"]                          = "base",
    -- entry
    ["archive_entry.c"]                            = "entry",
    ["archive_entry_copy_bhfi.c"]                  = "entry",
    ["archive_entry_copy_stat.c"]                  = "entry",
    ["archive_entry_link_resolver.c"]              = "entry",
    ["archive_entry_sparse.c"]                     = "entry",
    ["archive_entry_stat.c"]                       = "entry",
    ["archive_entry_strmode.c"]                    = "entry",
    ["archive_entry_xattr.c"]                      = "entry",
    -- acl
    ["archive_acl.c"]                              = "acl",
    ["archive_disk_acl_darwin.c"]                  = "acl",
    ["archive_disk_acl_freebsd.c"]                 = "acl",
    ["archive_disk_acl_linux.c"]                   = "acl",
    ["archive_disk_acl_sunos.c"]                   = "acl",
    -- disk
    ["archive_read_disk_entry_from_file.c"]        = "disk",
    ["archive_read_disk_posix.c"]                  = "disk",
    ["archive_read_disk_set_standard_lookup.c"]    = "disk",
    ["archive_read_disk_windows.c"]                = "disk",
    ["archive_read_extract.c"]                     = "disk",
    ["archive_read_extract2.c"]                    = "disk",
    ["archive_write_disk_posix.c"]                 = "disk",
    ["archive_write_disk_set_standard_lookup.c"]   = "disk",
    ["archive_write_disk_windows.c"]               = "disk",
    -- io
    ["archive_read.c"]                             = "io",
    ["archive_read_add_passphrase.c"]              = "io",
    ["archive_read_append_filter.c"]               = "io",
    ["archive_read_data_into_fd.c"]                = "io",
    ["archive_read_open_fd.c"]                     = "io",
    ["archive_read_open_file.c"]                   = "io",
    ["archive_read_open_filename.c"]               = "io",
    ["archive_read_open_memory.c"]                 = "io",
    ["archive_read_set_format.c"]                  = "io",
    ["archive_read_set_options.c"]                 = "io",
    ["archive_read_support_filter_none.c"]         = "io",
    ["archive_write.c"]                            = "io",
    ["archive_write_add_filter.c"]                 = "io",
    ["archive_write_add_filter_none.c"]            = "io",
    ["archive_write_open_fd.c"]                    = "io",
    ["archive_write_open_file.c"]                  = "io",
    ["archive_write_open_filename.c"]              = "io",
    ["archive_write_open_memory.c"]                = "io",
    ["archive_write_set_format.c"]                 = "io",
    ["archive_write_set_options.c"]                = "io",
    ["archive_write_set_passphrase.c"]             = "io",
    -- cryptor
    ["archive_cryptor.c"]                          = "cryptor",
    ["archive_digest.c"]                           = "cryptor",
    ["archive_hmac.c"]                             = "cryptor",
    ["archive_random.c"]                           = "cryptor",
    -- 13 per-filter atoms
    ["archive_read_support_filter_gzip.c"]         = "filter-gzip",
    ["archive_write_add_filter_gzip.c"]            = "filter-gzip",
    ["archive_read_support_filter_bzip2.c"]        = "filter-bzip2",
    ["archive_write_add_filter_bzip2.c"]           = "filter-bzip2",
    ["archive_read_support_filter_xz.c"]           = "filter-xz",
    ["archive_write_add_filter_xz.c"]              = "filter-xz",
    ["archive_read_support_filter_zstd.c"]         = "filter-zstd",
    ["archive_write_add_filter_zstd.c"]            = "filter-zstd",
    ["archive_read_support_filter_lz4.c"]          = "filter-lz4",
    ["archive_write_add_filter_lz4.c"]             = "filter-lz4",
    ["archive_read_support_filter_compress.c"]     = "filter-compress",
    ["archive_write_add_filter_compress.c"]        = "filter-compress",
    ["archive_read_support_filter_lzop.c"]         = "filter-lzop",
    ["archive_write_add_filter_lzop.c"]            = "filter-lzop",
    ["archive_read_support_filter_lrzip.c"]        = "filter-lrzip",
    ["archive_write_add_filter_lrzip.c"]           = "filter-lrzip",
    ["archive_read_support_filter_grzip.c"]        = "filter-grzip",
    ["archive_write_add_filter_grzip.c"]           = "filter-grzip",
    ["archive_read_support_filter_uu.c"]           = "filter-uu",
    ["archive_write_add_filter_uuencode.c"]        = "filter-uu",
    ["archive_write_add_filter_b64encode.c"]       = "filter-b64",
    ["archive_read_support_filter_rpm.c"]          = "filter-rpm",
    ["archive_read_support_filter_program.c"]      = "filter-program",
    ["archive_write_add_filter_program.c"]         = "filter-program",
    ["filter_fork_posix.c"]                        = "filter-program",
    ["filter_fork_windows.c"]                      = "filter-program",
    -- 21 per-format atoms
    ["archive_read_support_format_tar.c"]          = "format-tar",
    ["archive_read_support_format_zip.c"]          = "format-zip",
    ["archive_write_set_format_zip.c"]             = "format-zip",
    ["archive_read_support_format_7zip.c"]         = "format-7zip",
    ["archive_write_set_format_7zip.c"]            = "format-7zip",
    ["archive_read_support_format_cpio.c"]         = "format-cpio",
    ["archive_write_set_format_cpio.c"]            = "format-cpio",
    ["archive_write_set_format_cpio_binary.c"]     = "format-cpio",
    ["archive_write_set_format_cpio_newc.c"]       = "format-cpio",
    ["archive_write_set_format_cpio_odc.c"]        = "format-cpio",
    ["archive_read_support_format_ar.c"]           = "format-ar",
    ["archive_write_set_format_ar.c"]              = "format-ar",
    ["archive_read_support_format_iso9660.c"]      = "format-iso9660",
    ["archive_write_set_format_iso9660.c"]         = "format-iso9660",
    ["archive_read_support_format_rar.c"]          = "format-rar",
    ["archive_read_support_format_rar5.c"]         = "format-rar5",
    ["archive_read_support_format_xar.c"]          = "format-xar",
    ["archive_write_set_format_xar.c"]             = "format-xar",
    ["archive_read_support_format_cab.c"]          = "format-cab",
    ["archive_read_support_format_lha.c"]          = "format-lha",
    ["archive_read_support_format_mtree.c"]        = "format-mtree",
    ["archive_write_set_format_mtree.c"]           = "format-mtree",
    ["archive_read_support_format_warc.c"]         = "format-warc",
    ["archive_write_set_format_warc.c"]            = "format-warc",
    ["archive_read_support_format_raw.c"]          = "format-raw",
    ["archive_write_set_format_raw.c"]             = "format-raw",
    ["archive_read_support_format_empty.c"]        = "format-empty",
    ["archive_write_set_format_shar.c"]            = "format-shar",
    ["archive_write_set_format_v7tar.c"]           = "format-v7tar",
    ["archive_write_set_format_gnutar.c"]          = "format-gnutar",
    ["archive_write_set_format_pax.c"]             = "format-pax",
    ["archive_write_set_format_ustar.c"]           = "format-ustar",
    ["archive_write_set_format_filter_by_ext.c"]   = "format-filter-by-ext",
    -- 6 thin-assembly dispatcher glue files
    ["archive_read_support_filter_all.c"]          = "_assembly_glue",
    ["archive_read_support_filter_by_code.c"]      = "_assembly_glue",
    ["archive_write_add_filter_by_name.c"]         = "_assembly_glue",
    ["archive_read_support_format_all.c"]          = "_assembly_glue",
    ["archive_read_support_format_by_code.c"]      = "_assembly_glue",
    ["archive_write_set_format_by_name.c"]         = "_assembly_glue",
}

local ALL_ATOMS_ORDER = {
    "format-filter-by-ext",
    "format-tar", "format-pax", "format-gnutar", "format-ustar", "format-v7tar",
    "format-zip", "format-7zip", "format-cpio", "format-ar", "format-iso9660",
    "format-rar", "format-rar5", "format-xar", "format-cab", "format-lha",
    "format-mtree", "format-warc", "format-raw", "format-empty", "format-shar",
    "filter-gzip", "filter-bzip2", "filter-xz", "filter-zstd", "filter-lz4",
    "filter-compress", "filter-lzop", "filter-lrzip", "filter-grzip",
    "filter-uu", "filter-b64", "filter-rpm", "filter-program",
    "cryptor", "disk", "acl", "io", "entry", "base",
}

local function resolve_source_inputs(ctx)
    if ctx.mode ~= "source" then return nil end
    return ctx.use("plugins/recipe").resolve_inputs(ctx)
end

local function first_inc(dep)
    if not dep then return nil end
    if type(dep.includes) == "table" and dep.includes[1] then return dep.includes[1] end
    if dep.prefix then return util.join(dep.prefix, "include") end
    return nil
end

local function platform_filter_file(name, prof)
    local isWin = (prof.os == "windows")
    local isMac = (prof.os == "macos" or prof.os == "darwin")
    local isFreeBSD = (prof.os == "freebsd")
    local isLinux = (prof.os == "linux" or prof.os == "android")
    if name:match("_windows%.c$") or name == "archive_windows.c" or name == "archive_entry_copy_bhfi.c" then
        return isWin
    end
    if name:match("_posix%.c$") then return not isWin end
    if name == "archive_disk_acl_darwin.c" then return isMac end
    if name == "archive_disk_acl_freebsd.c" then return isFreeBSD end
    if name == "archive_disk_acl_linux.c" then return isLinux end
    if name == "archive_disk_acl_sunos.c" then return (prof.os == "sunos" or prof.os == "solaris") end
    return true
end

local function collect_atom_sources(fs, laDir, atomName, prof)
    local out = {}
    local files = fs.walk_files(laDir) or {}
    table.sort(files)
    for _, rel in ipairs(files) do
        local norm = rel:gsub("\\", "/")
        if not norm:find("/") and norm:match("%.c$") then
            local owner = SOURCE_MAP[norm]
            if not owner then
                error("E_RECIPE_SOURCE_DRIFT: libarchive unclassified upstream source libarchive/" .. norm)
            end
            if owner == atomName and platform_filter_file(norm, prof) then
                out[#out + 1] = util.join(laDir, norm)
            end
        end
    end
    assert(#out > 0, "libarchive/" .. atomName .. ": resolved 0 source files in " .. laDir)
    return out
end

function M.config()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "3.7.9")
            atomic.check_version_range(ctx.name, ver, "3.4.0", "8.99.99")

            local srcDir = recipe.acquire_source(ctx)
            local pmRaw = yaml.parse(assert(fs.read(util.join(ctx.port_dir, "..", "platform_macros.yaml")))) or {}
            local macros = atomic.resolve_platform_macros(pmRaw, prof)
            local maj, min, pat = ver:match("^(%d+)%.(%d+)%.(%d+)")
            maj, min, pat = tonumber(maj) or 3, tonumber(min) or 7, tonumber(pat) or 9
            macros.VERSION = ver
            macros.LIBARCHIVE_VERSION_STRING = ver
            macros.LIBARCHIVE_VERSION_NUMBER = string.format("%d%03d%03d", maj, min, pat)
            macros.BSDTAR_VERSION_STRING = ver
            macros.BSDCPIO_VERSION_STRING = ver
            macros.BSDCAT_VERSION_STRING = ver
            macros.BSDUNZIP_VERSION_STRING = ver

            local incDir = util.join(ctx.prefix, "include")
            local privDir = util.join(ctx.prefix, "share", "libarchive-internal")
            fs.mkdirs(incDir)
            fs.mkdirs(privDir)

            -- Render pure-platform config.h from build/cmake/config.h.in (ZERO codec feature macros in L0!)
            local cfgIn = util.join(srcDir, "build", "cmake", "config.h.in")
            atomic.render_config_h({
                output = util.join(privDir, "config.h"),
                template = fs.isfile(cfgIn) and cfgIn or nil,
                macros = macros,
                guard = "GCPKG_LIBARCHIVE_CONFIG_H",
            })

            -- Install public headers
            local srcLa = util.join(srcDir, "libarchive")
            for _, h in ipairs({ "archive.h", "archive_entry.h" }) do
                assert(fs.isfile(util.join(srcLa, h)), "libarchive/config: missing libarchive/" .. h)
                fs.copy(util.join(srcLa, h), util.join(incDir, h))
            end

            -- Copy internal libarchive/*.h headers (exclude vendored archive_blake2*.h so format-rar5 uses <blake2.h>!)
            for _, rel in ipairs(fs.walk_files(srcLa) or {}) do
                local norm = rel:gsub("\\", "/")
                if not norm:find("/") and norm:match("%.h$")
                    and norm ~= "archive_blake2.h"
                    and norm ~= "archive_blake2_impl.h"
                then
                    fs.copy(util.join(srcLa, norm), util.join(privDir, norm))
                end
            end

            local lic = util.join(srcDir, "COPYING")
            if fs.isfile(lic) then
                fs.mkdirs(util.join(ctx.prefix, "share", "doc", "libarchive"))
                fs.copy(lic, util.join(ctx.prefix, "share", "doc", "libarchive", "COPYING"))
            end

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "libarchive_config",
                target = "LibArchive::config",
                version = ver,
                kind = "INTERFACE",
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = "libarchive_config",
                file = "libarchive_config",
                description = "libarchive L0 pure-platform config and canonical headers",
                version = ver,
                libs = {},
            })
            return {
                includes = { incDir },
                libdirs = {},
                libs = {},
                cmake_package = "libarchive_config",
                cmake_target = "LibArchive::config",
                pc_name = "libarchive_config",
            }
        end,
    }
end

function M.atom(spec)
    assert(type(spec) == "table" and spec.atom_name and spec.lib_name, "libarchive/_common: missing atom spec")
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "3.7.9")
            atomic.check_version_range(ctx.name, ver, "3.4.0", "8.99.99")

            local cfgDep = assert(ctx.dep("ports/libarchive/config"), "missing ports/libarchive/config")
            local srcDir = recipe.acquire_source(ctx)
            local sources = collect_atom_sources(fs, util.join(srcDir, "libarchive"), spec.atom_name, prof)

            local privInc = util.join(cfgDep.prefix, "share", "libarchive-internal")
            local pubInc = util.join(cfgDep.prefix, "include")
            local incDirs = { privInc, pubInc, util.join(srcDir, "libarchive") }
            local defs = { "HAVE_CONFIG_H", "__LIBARCHIVE_BUILD" }
            if prof.os == "windows" then defs[#defs + 1] = "LIBARCHIVE_STATIC" end

            -- Feature-scoped defines + minimal owning third-party headers ONLY on the atom that consumes them!
            local zDep      = ctx.dep("ports/zlib--madler/libz") or ctx.dep("ports/zlib--madler")
            local bzDep     = ctx.dep("ports/bzip2--sourceware/libbz2") or ctx.dep("ports/bzip2--sourceware")
            local xzDep     = ctx.dep("ports/xz--tukaani-project/liblzma") or ctx.dep("ports/xz--tukaani-project")
            local zstdDep   = ctx.dep("ports/zstd--facebook/libzstd") or ctx.dep("ports/zstd--facebook")
            local lz4Dep    = ctx.dep("ports/lz4/liblz4") or ctx.dep("ports/lz4")
            local xxh32Dep  = ctx.dep("ports/xxhash--cyan4973/xxh32")
            local xxhHdrDep = ctx.dep("ports/xxhash--cyan4973/headers")
            local b2spDep   = ctx.dep("ports/libb2--blake2/blake2sp")
            local b2HdrDep  = ctx.dep("ports/libb2--blake2/headers")
            local cryptoDep = ctx.dep("ports/openssl/crypto")
            local expatDep  = ctx.dep("ports/expat--libexpat/libexpat") or ctx.dep("ports/expat--libexpat")

            if zDep then
                defs[#defs + 1] = "HAVE_ZLIB_H=1"
                defs[#defs + 1] = "HAVE_LIBZ=1"
                local i = first_inc(zDep); if i then incDirs[#incDirs + 1] = i end
            end
            if bzDep then
                defs[#defs + 1] = "HAVE_BZLIB_H=1"
                defs[#defs + 1] = "HAVE_LIBBZ2=1"
                local i = first_inc(bzDep); if i then incDirs[#incDirs + 1] = i end
            end
            if xzDep then
                defs[#defs + 1] = "HAVE_LZMA_H=1"
                defs[#defs + 1] = "HAVE_LIBLZMA=1"
                defs[#defs + 1] = "HAVE_LZMA_STREAM_ENCODER_MT=1"
                local i = first_inc(xzDep); if i then incDirs[#incDirs + 1] = i end
            end
            if zstdDep then
                defs[#defs + 1] = "HAVE_ZSTD_H=1"
                defs[#defs + 1] = "HAVE_LIBZSTD=1"
                defs[#defs + 1] = "HAVE_LIBZSTD_COMPRESSOR=1"
                local i = first_inc(zstdDep); if i then incDirs[#incDirs + 1] = i end
            end
            if lz4Dep then
                defs[#defs + 1] = "HAVE_LZ4_H=1"
                defs[#defs + 1] = "HAVE_LZ4HC_H=1"
                defs[#defs + 1] = "HAVE_LIBLZ4=1"
                local i = first_inc(lz4Dep); if i then incDirs[#incDirs + 1] = i end
            end
            if cryptoDep then
                defs[#defs + 1] = "HAVE_LIBCRYPTO=1"
                defs[#defs + 1] = "HAVE_OPENSSL_EVP_H=1"
                defs[#defs + 1] = "HAVE_OPENSSL_MD5_H=1"
                defs[#defs + 1] = "HAVE_OPENSSL_RIPEMD_H=1"
                defs[#defs + 1] = "HAVE_OPENSSL_SHA_H=1"
                defs[#defs + 1] = "ARCHIVE_CRYPTO_MD5_OPENSSL=1"
                defs[#defs + 1] = "ARCHIVE_CRYPTO_RMD160_OPENSSL=1"
                defs[#defs + 1] = "ARCHIVE_CRYPTO_SHA1_OPENSSL=1"
                defs[#defs + 1] = "ARCHIVE_CRYPTO_SHA256_OPENSSL=1"
                defs[#defs + 1] = "ARCHIVE_CRYPTO_SHA384_OPENSSL=1"
                defs[#defs + 1] = "ARCHIVE_CRYPTO_SHA512_OPENSSL=1"
                local i = first_inc(cryptoDep); if i then incDirs[#incDirs + 1] = i end
            end
            if expatDep then
                defs[#defs + 1] = "HAVE_EXPAT_H=1"
                defs[#defs + 1] = "HAVE_LIBEXPAT=1"
                local i = first_inc(expatDep); if i then incDirs[#incDirs + 1] = i end
            end

            -- §7.0.1 Criterion 3 & §7.0.4:
            -- `filter-lz4`: replace vendored `libarchive/xxhash.c` with thin bridge to `ports/xxhash--cyan4973/xxh32`!
            if spec.atom_name == "filter-lz4" then
                assert(xxh32Dep, "libarchive/filter-lz4: missing owning atom ports/xxhash--cyan4973/xxh32")
                local xi = first_inc(xxhHdrDep) or first_inc(xxh32Dep)
                if xi then incDirs[#incDirs + 1] = xi end
                local bridgePath = util.join(ctx.build_dir, "gcpkg_xxhash_bridge.c")
                fs.write(bridgePath, [[
/* gcpkg §7.0.4 bridge: forwards libarchive __archive_xxhash directly to ports/xxhash--cyan4973/xxh32 (ZERO vendored xxhash.c) */
#include <stddef.h>
#include <xxhash.h>

struct archive_xxhash {
    unsigned int  (*XXH32)(const void *input, unsigned int len, unsigned int seed);
    void*         (*XXH32_init)(unsigned int seed);
    XXH_errorcode (*XXH32_update)(void *state, const void *input, unsigned int len);
    unsigned int  (*XXH32_digest)(void *state);
};

static unsigned int gcpkg_la_xxh32(const void *input, unsigned int len, unsigned int seed) {
    return (unsigned int)XXH32(input, (size_t)len, (XXH32_hash_t)seed);
}
static void *gcpkg_la_xxh32_init(unsigned int seed) {
    XXH32_state_t *st = XXH32_createState();
    if (st != NULL) XXH32_reset(st, (XXH32_hash_t)seed);
    return (void *)st;
}
static XXH_errorcode gcpkg_la_xxh32_update(void *state, const void *input, unsigned int len) {
    return XXH32_update((XXH32_state_t *)state, input, (size_t)len);
}
static unsigned int gcpkg_la_xxh32_digest(void *state) {
    unsigned int h = (unsigned int)XXH32_digest((XXH32_state_t *)state);
    XXH32_freeState((XXH32_state_t *)state);
    return h;
}

const struct archive_xxhash __archive_xxhash = {
    gcpkg_la_xxh32,
    gcpkg_la_xxh32_init,
    gcpkg_la_xxh32_update,
    gcpkg_la_xxh32_digest,
};
]])
                sources[#sources + 1] = bridgePath
            end

            -- `format-rar5`: strip vendored `archive_blake2*_ref.c` and use owning `ports/libb2--blake2/blake2sp`!
            if spec.atom_name == "format-rar5" then
                assert(b2spDep, "libarchive/format-rar5: missing owning atom ports/libb2--blake2/blake2sp")
                defs[#defs + 1] = "HAVE_BLAKE2_H=1"
                defs[#defs + 1] = "HAVE_LIBB2=1"
                local bi = first_inc(b2HdrDep) or first_inc(b2spDep)
                if bi then table.insert(incDirs, 1, bi) end
            end

            fs.mkdirs(util.join(ctx.prefix, "include"))
            atomic.build_atomic_lib(ctx, {
                lib_name = spec.lib_name,
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = util.uniq(incDirs),
                defines = defs,
            })

            local libNames = atomic.shared_lib_names(spec.lib_name, ver, "13", prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = spec.cmake_package,
                target = spec.cmake_target,
                version = ver,
                kind = "STATIC",
                location = "lib/" .. libNames.static,
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = spec.pc_name,
                file = spec.pc_name,
                description = spec.description or ("libarchive atomic component: " .. spec.atom_name),
                version = ver,
                libs = { "-l" .. spec.lib_name },
            })
            return {
                linkage = "static",
                includes = { pubInc },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { spec.lib_name },
                cmake_package = spec.cmake_package,
                cmake_target = spec.cmake_target,
                pc_name = spec.pc_name,
            }
        end,
    }
end

function M.lib()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                return ctx.use("plugins/recipe").install_channel(ctx)
            end

            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "3.7.9")
            local sover = "13"
            local isShared = (ctx.active_features and ctx.active_features.shared == true)
            atomic.check_version_range(ctx.name, ver, "3.4.0", "8.99.99")

            local cfgDep = assert(ctx.dep("ports/libarchive/config"), "missing ports/libarchive/config")
            local srcDir = recipe.acquire_source(ctx)
            local privInc = util.join(cfgDep.prefix, "share", "libarchive-internal")
            local pubInc = util.join(cfgDep.prefix, "include")
            local laSrc = util.join(srcDir, "libarchive")

            -- §7.0.4 Patch the 6 tiny dispatcher glue files to omit any disabled filter/format atom!
            local filterAllSrc = util.join(laSrc, "archive_read_support_filter_all.c")
            local filterByCodeSrc = util.join(laSrc, "archive_read_support_filter_by_code.c")
            local filterByNameSrc = util.join(laSrc, "archive_write_add_filter_by_name.c")
            local formatAllSrc = util.join(laSrc, "archive_read_support_format_all.c")
            local formatByCodeSrc = util.join(laSrc, "archive_read_support_format_by_code.c")
            local formatByNameSrc = util.join(laSrc, "archive_write_set_format_by_name.c")

            local optFilters = {
                { atom = "filter-gzip",  rfn = "archive_read_support_filter_gzip(a);",  wfn = "archive_write_add_filter_gzip" },
                { atom = "filter-bzip2", rfn = "archive_read_support_filter_bzip2(a);", wfn = "archive_write_add_filter_bzip2" },
                { atom = "filter-xz",    rfn = "archive_read_support_filter_xz(a);",    wfn = "archive_write_add_filter_xz", extra_rfn = { "archive_read_support_filter_lzma(a);", "archive_read_support_filter_lzip(a);" } },
                { atom = "filter-zstd",  rfn = "archive_read_support_filter_zstd(a);",  wfn = "archive_write_add_filter_zstd" },
                { atom = "filter-lz4",   rfn = "archive_read_support_filter_lz4(a);",   wfn = "archive_write_add_filter_lz4" },
            }
            local fAllRules = {}
            for _, of in ipairs(optFilters) do
                if not ctx.dep("ports/libarchive/" .. of.atom) then
                    fAllRules[#fAllRules + 1] = {
                        desc = "omit disabled " .. of.atom,
                        find = of.rfn,
                        replace = "/* gcpkg: " .. of.atom .. " disabled */",
                        min_matches = 1, max_matches = 1,
                    }
                    for _, er in ipairs(of.extra_rfn or {}) do
                        fAllRules[#fAllRules + 1] = {
                            desc = "omit disabled " .. er,
                            find = er,
                            replace = "/* gcpkg: " .. of.atom .. " disabled */",
                            min_matches = 0, max_matches = 1,
                        }
                    end
                end
            end
            if #fAllRules > 0 then
                local dst = util.join(ctx.build_dir, "glue-src", "archive_read_support_filter_all.c")
                atomic.patch_file_anchors(filterAllSrc, dst, fAllRules, { port = ctx.name })
                filterAllSrc = dst
            end

            local optFormats = {
                { atom = "format-xar",  rfn = "archive_read_support_format_xar(a);" },
                { atom = "format-rar5", rfn = "archive_read_support_format_rar5(a);" },
                { atom = "format-7zip", rfn = "archive_read_support_format_7zip(a);" },
            }
            local fmtAllRules = {}
            for _, of in ipairs(optFormats) do
                if not ctx.dep("ports/libarchive/" .. of.atom) then
                    fmtAllRules[#fmtAllRules + 1] = {
                        desc = "omit disabled " .. of.atom,
                        find = of.rfn,
                        replace = "/* gcpkg: " .. of.atom .. " disabled */",
                        min_matches = 1, max_matches = 1,
                    }
                end
            end
            if #fmtAllRules > 0 then
                local dst = util.join(ctx.build_dir, "glue-src", "archive_read_support_format_all.c")
                atomic.patch_file_anchors(formatAllSrc, dst, fmtAllRules, { port = ctx.name })
                formatAllSrc = dst
            end

            local glueSources = {
                filterAllSrc, filterByCodeSrc, filterByNameSrc,
                formatAllSrc, formatByCodeSrc, formatByNameSrc,
            }

            local atomArchives = {}
            for _, atomName in ipairs(ALL_ATOMS_ORDER) do
                local dm = ctx.dep("ports/libarchive/" .. atomName)
                if dm then
                    local libBase = "la_" .. atomName:gsub("%-", "_")
                    atomArchives[#atomArchives + 1] = assert(atomic.find_dep_lib(dm, { libBase }, { static_only = true }), "missing archive for libarchive/" .. atomName)
                end
            end

            local extLibs, rpathDeps, findDeps, linkTargets, pcReqs = {}, {}, {}, {}, {}
            local function add_ext(dep, libNames, defPkg, defTgt, defPc)
                if not dep then return end
                local p = assert(atomic.find_dep_lib(dep, libNames), "libarchive/lib: missing library for " .. tostring(dep.name or defPkg))
                extLibs[#extLibs + 1] = p
                if dep.scope ~= "system" and dep.key then
                    rpathDeps[#rpathDeps + 1] = dep.key
                    findDeps[#findDeps + 1] = {
                        package = dep.cmake_package or defPkg,
                        target = dep.cmake_target or defTgt,
                        key = dep.key,
                    }
                    linkTargets[#linkTargets + 1] = dep.cmake_target or defTgt
                else
                    linkTargets[#linkTargets + 1] = libNames[1]
                end
                pcReqs[#pcReqs + 1] = dep.pc_name or defPc
            end

            add_ext(ctx.dep("ports/zlib--madler/libz") or ctx.dep("ports/zlib--madler"), { "z", "zlib" }, "ZLIB", "ZLIB::ZLIB", "zlib")
            add_ext(ctx.dep("ports/bzip2--sourceware/libbz2") or ctx.dep("ports/bzip2--sourceware"), { "bz2" }, "BZip2", "BZip2::BZip2", "bzip2")
            add_ext(ctx.dep("ports/xz--tukaani-project/liblzma") or ctx.dep("ports/xz--tukaani-project"), { "lzma" }, "LibLZMA", "LibLZMA::LibLZMA", "liblzma")
            add_ext(ctx.dep("ports/zstd--facebook/libzstd") or ctx.dep("ports/zstd--facebook"), { "zstd" }, "zstd", "zstd::libzstd", "libzstd")
            add_ext(ctx.dep("ports/lz4/liblz4") or ctx.dep("ports/lz4"), { "lz4" }, "lz4", "lz4::lz4", "liblz4")
            add_ext(ctx.dep("ports/xxhash--cyan4973/xxh32"), { "xxh32" }, "xxHash_xxh32", "xxHash::xxh32", "xxhash_xxh32")
            add_ext(ctx.dep("ports/libb2--blake2/blake2sp"), { "b2_blake2sp" }, "libb2_blake2sp", "libb2::blake2sp", "libb2_blake2sp")
            add_ext(ctx.dep("ports/libb2--blake2/blake2s"), { "b2_blake2s" }, "libb2_blake2s", "libb2::blake2s", "libb2_blake2s")
            add_ext(ctx.dep("ports/openssl/crypto"), { "crypto" }, "OpenSSLCrypto", "OpenSSL::Crypto", "libcrypto")
            add_ext(ctx.dep("ports/expat--libexpat/libexpat") or ctx.dep("ports/expat--libexpat"), { "expat" }, "EXPAT", "EXPAT::EXPAT", "expat")

            local sysLibs = {}
            if prof.posix and prof.os ~= "macos" then
                sysLibs[#sysLibs + 1] = "pthread"
            elseif prof.os == "windows" then
                sysLibs[#sysLibs + 1] = "bcrypt"
            end
            local allLinkLibs = {}
            for _, l in ipairs(extLibs) do allLinkLibs[#allLinkLibs + 1] = l end
            for _, s in ipairs(sysLibs) do allLinkLibs[#allLinkLibs + 1] = s end

            local glueDefs = { "HAVE_CONFIG_H", "__LIBARCHIVE_BUILD" }
            if (not isShared) and prof.os == "windows" then glueDefs[#glueDefs + 1] = "LIBARCHIVE_STATIC" end

            atomic.assemble_library(ctx, {
                lib_name = "archive",
                version = ver,
                soversion = sover,
                shared = isShared,
                atom_archives = atomArchives,
                glue_sources = glueSources,
                include_dirs = { privInc, pubInc, laSrc },
                defines = glueDefs,
                link_libs = allLinkLibs,
                dep_keys = util.uniq(rpathDeps),
            })
            local names = atomic.shared_lib_names("archive", ver, sover, prof.os)

            local dstInc = util.join(ctx.prefix, "include")
            fs.mkdirs(dstInc)
            for _, h in ipairs({ "archive.h", "archive_entry.h" }) do
                fs.copy(util.join(pubInc, h), util.join(dstInc, h))
            end
            local docSrc = util.join(cfgDep.prefix, "share", "doc", "libarchive", "COPYING")
            if fs.isfile(docSrc) then
                fs.mkdirs(util.join(ctx.prefix, "share", "doc", "libarchive"))
                fs.copy(docSrc, util.join(ctx.prefix, "share", "doc", "libarchive", "COPYING"))
            end

            local fullLinkTargets = {}
            for _, t in ipairs(linkTargets) do fullLinkTargets[#fullLinkTargets + 1] = t end
            for _, s in ipairs(sysLibs) do fullLinkTargets[#fullLinkTargets + 1] = s end

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "LibArchive",
                target = "LibArchive::LibArchive",
                version = ver,
                kind = isShared and "SHARED" or "STATIC",
                location = "lib/" .. (isShared and names.real or names.static),
                soname = isShared and names.soname or nil,
                find_deps = findDeps,
                link_libraries = fullLinkTargets,
                compile_definitions = isShared and {} or { "LIBARCHIVE_STATIC" },
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = "libarchive",
                file = "libarchive",
                description = "library that can create and read several streaming archive formats (thin-assembled from 40 atoms)",
                version = ver,
                requires_private = util.uniq(pcReqs),
                libs = { "-larchive" },
                cflags = isShared and {} or { "-DLIBARCHIVE_STATIC" },
            })
            return {
                linkage = isShared and "shared" or "static",
                includes = { dstInc },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "archive" },
                defines = isShared and {} or { "LIBARCHIVE_STATIC" },
                binaries = {},
                cmake_package = "LibArchive",
                cmake_target = "LibArchive::LibArchive",
                pc_name = "libarchive",
            }
        end,
    }
end

function M.fe()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "3.7.9")
            atomic.check_version_range(ctx.name, ver, "3.4.0", "8.99.99")

            local cfgDep = assert(ctx.dep("ports/libarchive/config"), "missing ports/libarchive/config")
            local srcDir = recipe.acquire_source(ctx)
            local feDir = util.join(srcDir, "libarchive_fe")
            local sources = {
                util.join(feDir, "err.c"),
                util.join(feDir, "line_reader.c"),
                util.join(feDir, "passphrase.c"),
            }
            local incDir = util.join(ctx.prefix, "include", "libarchive_fe")
            fs.mkdirs(incDir)
            for _, rel in ipairs(fs.walk_files(feDir) or {}) do
                if rel:match("%.h$") then fs.copy(util.join(feDir, rel), util.join(incDir, rel)) end
            end

            atomic.build_atomic_lib(ctx, {
                lib_name = "archive_fe",
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = {
                    util.join(cfgDep.prefix, "share", "libarchive-internal"),
                    util.join(cfgDep.prefix, "include"),
                    feDir,
                },
                defines = { "HAVE_CONFIG_H" },
            })
            local libNames = atomic.shared_lib_names("archive_fe", ver, "13", prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "libarchive_fe",
                target = "LibArchive::fe",
                version = ver,
                kind = "STATIC",
                location = "lib/" .. libNames.static,
                artifact_key = ctx.key,
            })
            return {
                linkage = "static",
                includes = { util.join(ctx.prefix, "include") },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "archive_fe" },
                cmake_package = "libarchive_fe",
                cmake_target = "LibArchive::fe",
            }
        end,
    }
end

function M.cli(spec)
    assert(type(spec) == "table" and spec.exe_name and spec.src_subdir, "libarchive/_common: missing cli spec")
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "3.7.9")
            atomic.check_version_range(ctx.name, ver, "3.4.0", "8.99.99")

            local cfgDep = assert(ctx.dep("ports/libarchive/config"), "missing ports/libarchive/config")
            local feDep = assert(ctx.dep("ports/libarchive/fe"), "missing ports/libarchive/fe")
            local libDep = assert(ctx.dep("ports/libarchive/lib"), "missing ports/libarchive/lib")
            local srcDir = recipe.acquire_source(ctx)
            local subDir = util.join(srcDir, spec.src_subdir)

            local sources = {}
            local files = fs.walk_files(subDir) or {}
            table.sort(files)
            for _, rel in ipairs(files) do
                local norm = rel:gsub("\\", "/")
                if not norm:find("/") and norm:match("%.c$") then
                    local isWinFile = norm:match("_windows%.c$") ~= nil
                    if (isWinFile and prof.os == "windows") or (not isWinFile) then
                        sources[#sources + 1] = util.join(subDir, norm)
                    end
                end
            end
            assert(#sources > 0, "libarchive/" .. spec.exe_name .. ": resolved 0 source files")

            local linkLibs, rpathDeps = {}, {}
            linkLibs[#linkLibs + 1] = assert(atomic.find_dep_lib(feDep, { "archive_fe" }, { static_only = true }), "missing libarchive_fe")
            linkLibs[#linkLibs + 1] = assert(atomic.find_dep_lib(libDep, { "archive" }), "missing libarchive")
            if libDep.scope ~= "system" and libDep.key then rpathDeps[#rpathDeps + 1] = libDep.key end
            for _, dm in ipairs(atomic.collect_link_closure(ctx, { libDep })) do
                if dm.key ~= libDep.key and dm.key ~= feDep.key and dm.exports_link_artifacts ~= false and #(dm.libs or {}) > 0 then
                    local lp = atomic.find_dep_lib(dm, dm.libs)
                    if lp then linkLibs[#linkLibs + 1] = lp end
                    if dm.scope ~= "system" and dm.key then rpathDeps[#rpathDeps + 1] = dm.key end
                end
            end
            if prof.posix and prof.os ~= "macos" then linkLibs[#linkLibs + 1] = "pthread" end

            local defs = { "HAVE_CONFIG_H" }
            if libDep.linkage ~= "shared" then defs[#defs + 1] = "LIBARCHIVE_STATIC" end

            atomic.build_atomic_exe(ctx, {
                exe_name = spec.exe_name,
                version = ver,
                sources = sources,
                include_dirs = {
                    util.join(cfgDep.prefix, "share", "libarchive-internal"),
                    util.join(cfgDep.prefix, "include"),
                    util.join(feDep.prefix, "include"),
                    util.join(feDep.prefix, "include", "libarchive_fe"),
                    subDir,
                    srcDir,
                },
                defines = defs,
                link_libs = linkLibs,
                dep_keys = util.uniq(rpathDeps),
            })
            return { binaries = { util.join(ctx.prefix, "bin") }, exports_link_artifacts = false }
        end,
    }
end

return M
