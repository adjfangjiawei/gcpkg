-- Unified Lightweight Atomic Build Engine for `ports/patch--gnu/*` (Redline 6 / §7.3).
-- Architecture (ZERO GNU Autotools `./configure`!):
--   L0 `ports/patch--gnu/config` : pure-platform `config.h` + `configmake.h` + internal headers
--   L1 `ports/patch--gnu/gnulib` : minimal unconditional `lib/*.c` support archive
--   L2 `ports/patch--gnu/pch`    : unified/context/normal/ed/git patch parser (`src/pch.c`)
--   L2 `ports/patch--gnu/merge`  : 3-way merge engine (`src/merge.c`)
--   L2 `ports/patch--gnu/inp`    : buffered file input & line-index cache (`src/inp.c`)
--   L2 `ports/patch--gnu/util`   : safe file/FD operations, backups, version (`src/util.c`, `src/safe.c`, `src/version.c`)
--   L3 `ports/patch--gnu/cli`    : `src/patch.c` linking atoms -> `bin/patch`
--   Root `ports/patch--gnu`      : Stage-0 external / channel or zero-rebuild umbrella for `cli`
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local GNULIB_BASE_SOURCES = {
    "argmatch.c",
    "backupfile.c",
    "backup-find.c",
    "bitrotate.c",
    "c-ctype.c",
    "c-strcasecmp.c",
    "c-strncasecmp.c",
    "cloexec.c",
    "opendir-safer.c",
    "dirname.c",
    "basename.c",
    "dirname-lgpl.c",
    "basename-lgpl.c",
    "stripslash.c",
    "exitfail.c",
    "chmodat.c",
    "chownat.c",
    "fd-hook.c",
    "fd-safer-flag.c",
    "dup-safer-flag.c",
    "filenamecat-lgpl.c",
    "full-write.c",
    "getprogname.c",
    "gettime.c",
    "hard-locale.c",
    "hash.c",
    "gl_linked_list.c",
    "gl_list.c",
    "localcharset.c",
    "malloca.c",
    "nstrftime.c",
    "openat-die.c",
    "parse-datetime.c",
    "progname.c",
    "quotearg.c",
    "renameat2.c",
    "safe-write.c",
    "safe-read.c",
    "save-cwd.c",
    "stat-time.c",
    "statat.c",
    "tempname.c",
    "timespec.c",
    "unistd.c",
    "dup-safer.c",
    "fd-safer.c",
    "pipe-safer.c",
    "utimens.c",
    "verror.c",
    "wctype-h.c",
    "xmalloc.c",
    "xalloc-die.c",
    "gl_xlist.c",
    "xmemdup0.c",
    "xsize.c",
    "xstrndup.c",
    "xvasprintf.c",
    "xasprintf.c",
    "time_rz.c",
    "localtime-buffer.c",
}

local SRC_ATOM_MAP = {
    pch   = { "pch.c" },
    merge = { "merge.c" },
    inp   = { "inp.c" },
    util  = { "util.c", "safe.c", "version.c" },
}

local function resolve_source_inputs(ctx)
    if ctx.mode ~= "source" then return nil end
    return ctx.use("plugins/recipe").resolve_inputs(ctx)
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
            local ver = tostring(ctx.version or "2.7.6")
            atomic.check_version_range(ctx.name, ver, "2.6.0", "3.99.99")

            local srcDir = recipe.acquire_source(ctx)
            local pmRaw = yaml.parse(assert(fs.read(util.join(ctx.port_dir, "..", "platform_macros.yaml")))) or {}
            local macros = atomic.resolve_platform_macros(pmRaw.macros or {}, prof)
            macros.VERSION = '"' .. ver .. '"'
            macros.PACKAGE_VERSION = '"' .. ver .. '"'
            macros.PACKAGE_STRING = '"GNU patch ' .. ver .. '"'

            local privDir = util.join(ctx.prefix, "share", "patch-internal")
            local libHdrDir = util.join(privDir, "lib")
            local srcHdrDir = util.join(privDir, "src")
            fs.mkdirs(libHdrDir)
            fs.mkdirs(srcHdrDir)
            fs.mkdirs(util.join(ctx.prefix, "include"))

            local cfgPath = util.join(privDir, "config.h")
            atomic.render_config_h({ output = cfgPath, macros = macros, guard = "GCPKG_GNU_PATCH_CONFIG_H" })
            -- Append standard gnulib helper macros expected by patch 2.7.x sources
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
#define _Noreturn __attribute__((__noreturn__))
#define _GL_ARG_NONNULL(params)
#define _GL_CMP(n1, n2) (((n1) > (n2)) - ((n1) < (n2)))
#endif
#ifndef ENABLE_MERGE
#define ENABLE_MERGE 1
#endif
#ifndef ED_PROGRAM
#define ED_PROGRAM "ed"
#endif
]]
            fs.write(cfgPath, (fs.read(cfgPath) or "") .. "\n" .. cfgExtra)

            local finalPref = (ctx.final_prefix or ctx.logical_prefix or "/usr/local"):gsub("\\", "/")
            fs.write(util.join(libHdrDir, "configmake.h"), string.format([[
#define PREFIX "%s"
#define LOCALEDIR "%s/share/locale"
#define LIBDIR "%s/lib"
]], finalPref, finalPref, finalPref))

            -- Copy internal lib/*.h and src/*.h
            for _, rel in ipairs(fs.walk_files(util.join(srcDir, "lib")) or {}) do
                local norm = rel:gsub("\\", "/")
                if not norm:find("/") and norm:match("%.h$") and not norm:match("%.in%.h$") then
                    fs.copy(util.join(srcDir, "lib", norm), util.join(libHdrDir, norm))
                end
            end
            for _, rel in ipairs(fs.walk_files(util.join(srcDir, "src")) or {}) do
                local norm = rel:gsub("\\", "/")
                if not norm:find("/") and norm:match("%.h$") then
                    fs.copy(util.join(srcDir, "src", norm), util.join(srcHdrDir, norm))
                end
            end

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "gnu_patch_config",
                target = "GNUPatch::config",
                version = ver,
                kind = "INTERFACE",
                artifact_key = ctx.key,
            })
            return {
                includes = { privDir, libHdrDir, srcHdrDir },
                libdirs = {},
                libs = {},
                cmake_package = "gnu_patch_config",
                cmake_target = "GNUPatch::config",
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
            local ver = tostring(ctx.version or "2.7.6")
            atomic.check_version_range(ctx.name, ver, "2.6.0", "3.99.99")

            local cfgDep = assert(ctx.dep("ports/patch--gnu/config"), "missing ports/patch--gnu/config")
            local srcDir = recipe.acquire_source(ctx)
            local libDir = util.join(srcDir, "lib")
            local sources = {}
            for _, fn in ipairs(GNULIB_BASE_SOURCES) do
                local p = util.join(libDir, fn)
                if fs.isfile(p) then sources[#sources + 1] = p end
            end
            -- Add platform-specific fallbacks only on non-glibc targets
            if prof.libc ~= "glibc" then
                for _, fn in ipairs({ "error.c", "group-member.c" }) do
                    local p = util.join(libDir, fn)
                    if fs.isfile(p) then sources[#sources + 1] = p end
                end
                if prof.os == "macos" or prof.os == "darwin" then
                    for _, fn in ipairs({ "mempcpy.c", "memrchr.c" }) do
                        local p = util.join(libDir, fn)
                        if fs.isfile(p) then sources[#sources + 1] = p end
                    end
                end
            end
            assert(#sources > 0, "patch--gnu/gnulib: resolved 0 source files")

            local privDir = util.join(cfgDep.prefix, "share", "patch-internal")
            fs.mkdirs(util.join(ctx.prefix, "include"))
            atomic.build_atomic_lib(ctx, {
                lib_name = "patch_gnulib",
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = { privDir, util.join(privDir, "lib"), libDir },
                defines = { "HAVE_CONFIG_H", "_GNU_SOURCE" },
            })
            local names = atomic.shared_lib_names("patch_gnulib", ver, "0", prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "gnu_patch_gnulib",
                target = "GNUPatch::gnulib",
                version = ver,
                kind = "STATIC",
                location = "lib/" .. names.static,
                artifact_key = ctx.key,
            })
            return {
                linkage = "static",
                includes = { privDir, util.join(privDir, "lib") },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "patch_gnulib" },
                cmake_package = "gnu_patch_gnulib",
                cmake_target = "GNUPatch::gnulib",
            }
        end,
    }
end

function M.atom(spec)
    assert(type(spec) == "table" and spec.atom_name and spec.lib_name, "patch--gnu/_common: missing atom spec")
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "2.7.6")
            atomic.check_version_range(ctx.name, ver, "2.6.0", "3.99.99")

            local cfgDep = assert(ctx.dep("ports/patch--gnu/config"), "missing ports/patch--gnu/config")
            local srcDir = recipe.acquire_source(ctx)
            local srcSub = util.join(srcDir, "src")
            local sources = {}
            for _, fn in ipairs(assert(SRC_ATOM_MAP[spec.atom_name], "unknown patch atom: " .. spec.atom_name)) do
                local p = util.join(srcSub, fn)
                assert(fs.isfile(p), "patch--gnu/" .. spec.atom_name .. ": missing src/" .. fn)
                sources[#sources + 1] = p
            end

            local privDir = util.join(cfgDep.prefix, "share", "patch-internal")
            fs.mkdirs(util.join(ctx.prefix, "include"))
            atomic.build_atomic_lib(ctx, {
                lib_name = spec.lib_name,
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = { privDir, util.join(privDir, "src"), util.join(privDir, "lib"), srcSub },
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
            local ver = tostring(ctx.version or "2.7.6")
            atomic.check_version_range(ctx.name, ver, "2.6.0", "3.99.99")

            local cfgDep = assert(ctx.dep("ports/patch--gnu/config"), "missing ports/patch--gnu/config")
            local srcDir = recipe.acquire_source(ctx)
            local mainC = util.join(srcDir, "src", "patch.c")
            assert(fs.isfile(mainC), "patch--gnu/cli: missing src/patch.c")

            local atomOrder = {
                { id = "ports/patch--gnu/pch",    lib = "patch_pch" },
                { id = "ports/patch--gnu/merge",  lib = "patch_merge" },
                { id = "ports/patch--gnu/inp",    lib = "patch_inp" },
                { id = "ports/patch--gnu/util",   lib = "patch_util" },
                { id = "ports/patch--gnu/gnulib", lib = "patch_gnulib" },
            }
            local linkLibs = {}
            local isMac = (prof.os == "macos" or prof.os == "darwin")
            if not isMac and prof.os ~= "windows" then linkLibs[#linkLibs + 1] = "-Wl,--start-group" end
            for _, a in ipairs(atomOrder) do
                local dm = assert(ctx.dep(a.id), "missing " .. a.id)
                linkLibs[#linkLibs + 1] = assert(atomic.find_dep_lib(dm, { a.lib }, { static_only = true }), "missing archive for " .. a.id)
            end
            if not isMac and prof.os ~= "windows" then linkLibs[#linkLibs + 1] = "-Wl,--end-group" end

            local privDir = util.join(cfgDep.prefix, "share", "patch-internal")
            atomic.build_atomic_exe(ctx, {
                exe_name = "patch",
                version = ver,
                sources = { mainC },
                include_dirs = { privDir, util.join(privDir, "src"), util.join(privDir, "lib"), util.join(srcDir, "src") },
                defines = { "HAVE_CONFIG_H", "_GNU_SOURCE" },
                link_libs = linkLibs,
                dep_keys = {},
            })
            return { binaries = { util.join(ctx.prefix, "bin") }, exports_link_artifacts = false }
        end,
    }
end

return M
