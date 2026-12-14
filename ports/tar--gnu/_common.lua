-- Unified Lightweight Atomic Build Engine for `ports/tar--gnu/*` (Redline 6 / §7.3).
-- Architecture (ZERO GNU Autotools `./configure`!):
--   L0 `ports/tar--gnu/config`         : pure-platform `config.h`, `rmt-command.h`, `configmake.h`, internal headers
--   L1 `ports/tar--gnu/gnulib`         : minimal unconditional `gnu/*.c` support archive (parsed statically from `gnu/Makefile.am`)
--   L1 `ports/tar--gnu/rmt`            : remote tape client (`lib/rtapelib.c`)
--   L1 `ports/tar--gnu/paxutils`       : shared pax utilities (`lib/{paxerror,paxexit-status,paxnames,wordsplit,xattr-at}.c`)
--   L2 `ports/tar--gnu/tar-create`     : archive creation, update, delete, suffix, transform, map
--   L2 `ports/tar--gnu/tar-extract`    : archive extraction, unlink, compare, system compression fork
--   L2 `ports/tar--gnu/tar-list`       : listing, block buffer, checkpoint, names, exclist, misc, utf8, warning, exit
--   L2 `ports/tar--gnu/tar-incremental`: GNU incremental snapshot engine (`src/incremen.c`)
--   L2 `ports/tar--gnu/tar-xattrs`     : extended attributes & PAX xheaders (`src/xattrs.c`, `src/xheader.c`)
--   L2 `ports/tar--gnu/tar-sparse`     : sparse file map codec (`src/sparse.c`)
--   L3 `ports/tar--gnu/cli`            : `src/tar.c` linking all atoms -> `bin/tar`
--   Root `ports/tar--gnu`              : Stage-0 external / OS channels or zero-rebuild umbrella for `cli`
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local SRC_ATOM_MAP = {
    ["tar-create"]      = { "create.c", "update.c", "delete.c", "suffix.c", "transform.c", "map.c" },
    ["tar-extract"]     = { "extract.c", "unlink.c", "compare.c", "system.c" },
    ["tar-list"]        = { "list.c", "buffer.c", "checkpoint.c", "names.c", "exclist.c", "misc.c", "utf8.c", "warning.c", "exit.c" },
    ["tar-incremental"] = { "incremen.c" },
    ["tar-xattrs"]      = { "xattrs.c", "xheader.c" },
    ["tar-sparse"]      = { "sparse.c" },
}

local function resolve_source_inputs(ctx)
    if ctx.mode ~= "source" then return nil end
    return ctx.use("plugins/recipe").resolve_inputs(ctx)
end

-- Extract strictly unconditional `libgnu_a_SOURCES += ...` entries from `gnu/Makefile.am`
-- (skipping `if GL_COND_OBJ_*` replacement blocks on modern POSIX, ZERO `./configure`!).
local function parse_unconditional_gnulib_sources(fs, gnuDir, prof)
    local mkText = assert(fs.read(util.join(gnuDir, "Makefile.am")), "tar--gnu/gnulib: missing gnu/Makefile.am")
    local depth = 0
    local seen, out = {}, {}
    for _, line in ipairs(util.split(mkText, "\n")) do
        local trimmed = util.trim(line)
        if trimmed:match("^if%s+") then
            depth = depth + 1
        elseif trimmed:match("^endif") then
            if depth > 0 then depth = depth - 1 end
        elseif depth == 0 then
            local rhs = trimmed:match("^libgnu_a_SOURCES%s*%+=%s*(.+)$")
            if rhs then
                for tok in rhs:gmatch("%S+") do
                    local fn = tok:gsub("%.y$", ".c")
                    if fn:match("%.c$") and not seen[fn] then
                        local full = util.join(gnuDir, fn)
                        if fs.isfile(full) then
                            seen[fn] = true
                            out[#out + 1] = full
                        end
                    end
                end
            end
        end
    end
    -- Non-glibc POSIX fallbacks (error, argp, mempcpy, memrchr, rawmemchr, obstack)
    if prof.libc ~= "glibc" then
        for _, fn in ipairs({ "error.c", "obstack.c", "rawmemchr.c", "strchrnul.c", "mempcpy.c", "memrchr.c" }) do
            local full = util.join(gnuDir, fn)
            if not seen[fn] and fs.isfile(full) then
                seen[fn] = true
                out[#out + 1] = full
            end
        end
    end
    assert(#out > 0, "tar--gnu/gnulib: resolved 0 unconditional gnu/*.c files")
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
            local ver = tostring(ctx.version or "1.35")
            atomic.check_version_range(ctx.name, ver, "1.30.0", "2.99.99")

            local srcDir = recipe.acquire_source(ctx)
            local pmRaw = yaml.parse(assert(fs.read(util.join(ctx.port_dir, "..", "platform_macros.yaml")))) or {}
            local macros = atomic.resolve_platform_macros(pmRaw.macros or {}, prof)
            macros.VERSION = '"' .. ver .. '"'
            macros.PACKAGE_VERSION = '"' .. ver .. '"'
            macros.PACKAGE_STRING = '"GNU tar ' .. ver .. '"'

            local privDir = util.join(ctx.prefix, "share", "tar-internal")
            local gnuHdrDir = util.join(privDir, "gnu")
            local libHdrDir = util.join(privDir, "lib")
            local srcHdrDir = util.join(privDir, "src")
            fs.mkdirs(gnuHdrDir)
            fs.mkdirs(libHdrDir)
            fs.mkdirs(srcHdrDir)
            fs.mkdirs(util.join(ctx.prefix, "include"))

            local cfgPath = util.join(privDir, "config.h")
            atomic.render_config_h({ output = cfgPath, macros = macros, guard = "GCPKG_GNU_TAR_CONFIG_H" })
            local cfgExtra = [[
#ifndef _GL_INLINE_HEADER_BEGIN
#define _GL_INLINE_HEADER_BEGIN
#define _GL_INLINE_HEADER_END
#define _GL_INLINE static inline
#define _GL_EXTERN_INLINE static inline
#define _GL_UNUSED __attribute__((__unused__))
#define _GL_ATTRIBUTE_PURE __attribute__((__pure__))
#define _GL_ATTRIBUTE_CONST __attribute__((__const__))
#define _GL_ATTRIBUTE_FORMAT_PRINTF(a,b) __attribute__((__format__(__printf__,a,b)))
#define _GL_ATTRIBUTE_MALLOC __attribute__((__malloc__))
#define _GL_ATTRIBUTE_ALLOC_SIZE(args)
#define _GL_ATTRIBUTE_NODISCARD
#define _GL_ARG_NONNULL(params)
#define _Noreturn __attribute__((__noreturn__))
#define _GL_CMP(n1, n2) (((n1) > (n2)) - ((n1) < (n2)))
#endif
#ifndef DEFAULT_RMT_COMMAND
#define DEFAULT_RMT_COMMAND "/usr/sbin/rmt"
#endif
]]
            fs.write(cfgPath, (fs.read(cfgPath) or "") .. "\n" .. cfgExtra)

            local finalPref = (ctx.final_prefix or ctx.logical_prefix or "/usr/local"):gsub("\\", "/")
            fs.write(util.join(gnuHdrDir, "configmake.h"), string.format([[
#define PREFIX "%s"
#define LOCALEDIR "%s/share/locale"
#define LIBDIR "%s/lib"
#define LIBEXECDIR "%s/libexec"
]], finalPref, finalPref, finalPref, finalPref))
            fs.write(util.join(libHdrDir, "rmt-command.h"), string.format('#ifndef DEFAULT_RMT_COMMAND\n#define DEFAULT_RMT_COMMAND "%s/libexec/rmt"\n#endif\n', finalPref))

            for _, pair in ipairs({
                { src = util.join(srcDir, "gnu"), dst = gnuHdrDir },
                { src = util.join(srcDir, "lib"), dst = libHdrDir },
                { src = util.join(srcDir, "src"), dst = srcHdrDir },
            }) do
                for _, rel in ipairs(fs.walk_files(pair.src) or {}) do
                    local norm = rel:gsub("\\", "/")
                    if norm:match("%.h$") and not norm:match("%.in%.h$") then
                        local dstF = util.join(pair.dst, norm)
                        fs.mkdirs(util.dirname(dstF))
                        fs.copy(util.join(pair.src, norm), dstF)
                    end
                end
            end

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "gnu_tar_config",
                target = "GNUTar::config",
                version = ver,
                kind = "INTERFACE",
                artifact_key = ctx.key,
            })
            return {
                includes = { privDir, gnuHdrDir, libHdrDir, srcHdrDir },
                libdirs = {},
                libs = {},
                cmake_package = "gnu_tar_config",
                cmake_target = "GNUTar::config",
            }
        end,
    }
end

function M.gnulib()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "1.35")
            atomic.check_version_range(ctx.name, ver, "1.30.0", "2.99.99")

            local cfgDep = assert(ctx.dep("ports/tar--gnu/config"), "missing ports/tar--gnu/config")
            local srcDir = recipe.acquire_source(ctx)
            local gnuDir = util.join(srcDir, "gnu")
            local sources = parse_unconditional_gnulib_sources(fs, gnuDir, prof)
            local privDir = util.join(cfgDep.prefix, "share", "tar-internal")

            fs.mkdirs(util.join(ctx.prefix, "include"))
            atomic.build_atomic_lib(ctx, {
                lib_name = "tar_gnulib",
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = { privDir, util.join(privDir, "gnu"), gnuDir },
                defines = { "HAVE_CONFIG_H", "_GNU_SOURCE" },
            })
            local names = atomic.shared_lib_names("tar_gnulib", ver, "0", prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "gnu_tar_gnulib",
                target = "GNUTar::gnulib",
                version = ver,
                kind = "STATIC",
                location = "lib/" .. names.static,
                artifact_key = ctx.key,
            })
            return {
                linkage = "static",
                includes = { privDir, util.join(privDir, "gnu") },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "tar_gnulib" },
                cmake_package = "gnu_tar_gnulib",
                cmake_target = "GNUTar::gnulib",
            }
        end,
    }
end

function M.rmt()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "1.35")
            local cfgDep = assert(ctx.dep("ports/tar--gnu/config"), "missing ports/tar--gnu/config")
            local srcDir = recipe.acquire_source(ctx)
            local privDir = util.join(cfgDep.prefix, "share", "tar-internal")
            local rtapelib = util.join(srcDir, "lib", "rtapelib.c")
            assert(fs.isfile(rtapelib), "tar--gnu/rmt: missing lib/rtapelib.c")

            fs.mkdirs(util.join(ctx.prefix, "include"))
            atomic.build_atomic_lib(ctx, {
                lib_name = "tar_rmt",
                version = ver,
                shared = false,
                sources = { rtapelib },
                include_dirs = { privDir, util.join(privDir, "lib"), util.join(privDir, "gnu"), util.join(srcDir, "lib") },
                defines = { "HAVE_CONFIG_H", "_GNU_SOURCE" },
            })
            local names = atomic.shared_lib_names("tar_rmt", ver, "0", prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "gnu_tar_rmt",
                target = "GNUTar::rmt",
                version = ver,
                kind = "STATIC",
                location = "lib/" .. names.static,
                artifact_key = ctx.key,
            })
            return {
                linkage = "static",
                includes = { privDir, util.join(privDir, "lib") },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "tar_rmt" },
                cmake_package = "gnu_tar_rmt",
                cmake_target = "GNUTar::rmt",
            }
        end,
    }
end

function M.paxutils()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "1.35")
            local cfgDep = assert(ctx.dep("ports/tar--gnu/config"), "missing ports/tar--gnu/config")
            local srcDir = recipe.acquire_source(ctx)
            local privDir = util.join(cfgDep.prefix, "share", "tar-internal")
            local libDir = util.join(srcDir, "lib")
            local sources = {}
            for _, fn in ipairs({ "paxerror.c", "paxexit-status.c", "paxnames.c", "wordsplit.c", "xattr-at.c" }) do
                local p = util.join(libDir, fn)
                if fs.isfile(p) then sources[#sources + 1] = p end
            end
            assert(#sources > 0, "tar--gnu/paxutils: resolved 0 lib/*.c files")

            fs.mkdirs(util.join(ctx.prefix, "include"))
            atomic.build_atomic_lib(ctx, {
                lib_name = "tar_paxutils",
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = { privDir, util.join(privDir, "lib"), util.join(privDir, "gnu"), libDir },
                defines = { "HAVE_CONFIG_H", "_GNU_SOURCE" },
            })
            local names = atomic.shared_lib_names("tar_paxutils", ver, "0", prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "gnu_tar_paxutils",
                target = "GNUTar::paxutils",
                version = ver,
                kind = "STATIC",
                location = "lib/" .. names.static,
                artifact_key = ctx.key,
            })
            return {
                linkage = "static",
                includes = { privDir, util.join(privDir, "lib") },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "tar_paxutils" },
                cmake_package = "gnu_tar_paxutils",
                cmake_target = "GNUTar::paxutils",
            }
        end,
    }
end

function M.atom(spec)
    assert(type(spec) == "table" and spec.atom_name and spec.lib_name, "tar--gnu/_common: missing atom spec")
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "1.35")
            local cfgDep = assert(ctx.dep("ports/tar--gnu/config"), "missing ports/tar--gnu/config")
            local srcDir = recipe.acquire_source(ctx)
            local srcSub = util.join(srcDir, "src")
            local sources = {}
            for _, fn in ipairs(assert(SRC_ATOM_MAP[spec.atom_name], "unknown tar atom: " .. spec.atom_name)) do
                local p = util.join(srcSub, fn)
                assert(fs.isfile(p), "tar--gnu/" .. spec.atom_name .. ": missing src/" .. fn)
                sources[#sources + 1] = p
            end
            local privDir = util.join(cfgDep.prefix, "share", "tar-internal")
            fs.mkdirs(util.join(ctx.prefix, "include"))
            atomic.build_atomic_lib(ctx, {
                lib_name = spec.lib_name,
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = { privDir, util.join(privDir, "src"), util.join(privDir, "lib"), util.join(privDir, "gnu"), srcSub },
                defines = { "HAVE_CONFIG_H", "_GNU_SOURCE" },
            })
            local names = atomic.shared_lib_names(spec.lib_name, ver, "0", prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = spec.cmake_package,
                target = spec.cmake_target,
                version = ver,
                kind = "STATIC",
                location = "lib/" .. names.static,
                artifact_key = ctx.key,
            })
            return {
                linkage = "static",
                includes = { privDir, util.join(privDir, "src") },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { spec.lib_name },
                cmake_package = spec.cmake_package,
                cmake_target = spec.cmake_target,
            }
        end,
    }
end

function M.cli()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "1.35")
            local cfgDep = assert(ctx.dep("ports/tar--gnu/config"), "missing ports/tar--gnu/config")
            local srcDir = recipe.acquire_source(ctx)
            local mainC = util.join(srcDir, "src", "tar.c")
            assert(fs.isfile(mainC), "tar--gnu/cli: missing src/tar.c")

            local atomOrder = {
                { id = "ports/tar--gnu/tar-create",      lib = "tar_create" },
                { id = "ports/tar--gnu/tar-extract",     lib = "tar_extract" },
                { id = "ports/tar--gnu/tar-list",        lib = "tar_list" },
                { id = "ports/tar--gnu/tar-incremental", lib = "tar_incremental" },
                { id = "ports/tar--gnu/tar-xattrs",      lib = "tar_xattrs" },
                { id = "ports/tar--gnu/tar-sparse",      lib = "tar_sparse" },
                { id = "ports/tar--gnu/paxutils",        lib = "tar_paxutils" },
                { id = "ports/tar--gnu/rmt",             lib = "tar_rmt" },
                { id = "ports/tar--gnu/gnulib",          lib = "tar_gnulib" },
            }
            local linkLibs = {}
            local isMac = (prof.os == "macos" or prof.os == "darwin")
            if not isMac and prof.os ~= "windows" then linkLibs[#linkLibs + 1] = "-Wl,--start-group" end
            for _, a in ipairs(atomOrder) do
                local dm = assert(ctx.dep(a.id), "missing " .. a.id)
                linkLibs[#linkLibs + 1] = assert(atomic.find_dep_lib(dm, { a.lib }, { static_only = true }), "missing archive for " .. a.id)
            end
            if not isMac and prof.os ~= "windows" then linkLibs[#linkLibs + 1] = "-Wl,--end-group" end

            local privDir = util.join(cfgDep.prefix, "share", "tar-internal")
            atomic.build_atomic_exe(ctx, {
                exe_name = "tar",
                version = ver,
                sources = { mainC },
                include_dirs = { privDir, util.join(privDir, "src"), util.join(privDir, "lib"), util.join(privDir, "gnu"), util.join(srcDir, "src") },
                defines = { "HAVE_CONFIG_H", "_GNU_SOURCE" },
                link_libs = linkLibs,
                dep_keys = {},
            })
            return { binaries = { util.join(ctx.prefix, "bin") }, exports_link_artifacts = false }
        end,
    }
end

return M
