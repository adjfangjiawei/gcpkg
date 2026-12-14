-- Unified Lightweight Atomic Build Engine for `ports/coreutils--gnu/*` (Redline 6 / §7.3).
-- Architecture (ZERO 50,000-line GNU coreutils `./configure`!):
--   L0 `ports/coreutils--gnu/config`     : pure-platform `config.h`, `configmake.h`, `version.h`, internal headers
--   L1 `ports/coreutils--gnu/gnulib-min` : minimal shared `lib/*.c` + `src/version.c` helper archive
--   L2 Single-tool single-atom ports     : `sha256sum`, `sha512sum`, `md5sum`, `b2sum`, `cp`, `mv`, `rm`, `mkdir`,
--                                          `ln`, `install`, `cat`, `head`, `tail`, `sort`, `uniq`, `tr`, `wc`,
--                                          `tee`, `env`, `realpath`, `mktemp` (each compiles ONLY its own tool!)
--   Root `ports/coreutils--gnu`          : Stage-0 external / OS channels or zero-rebuild umbrella composing atomic tools
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local GNULIB_MIN_FILES = {
    "argmatch.c", "argv-iter.c", "backupfile.c", "backup-find.c",
    "basename-lgpl.c", "basename.c", "bitrotate.c", "c-ctype.c",
    "c-strcasecmp.c", "c-strncasecmp.c", "c-strtod.c", "canon-host.c",
    "canonicalize.c", "careadlinkat.c", "cloexec.c", "close-stream.c",
    "closein.c", "closeout.c", "copy-file-range.c", "creat-safer.c",
    "cycle-check.c", "dirname-lgpl.c", "dirname.c", "dup-safer.c",
    "dup-safer-flag.c", "exitfail.c", "fadvise.c", "fclose.c",
    "fcntl-safer.c", "fd-hook.c", "fd-safer.c", "fd-safer-flag.c",
    "file-set.c", "file-type.c", "filemode.c", "filenamecat-lgpl.c",
    "filenamecat.c", "fopen-safer.c", "freading.c", "full-read.c",
    "full-write.c", "getprogname.c", "gettime.c", "hard-locale.c",
    "hash-pjw.c", "hash-triple.c", "hash-triple-simple.c", "hash.c",
    "heap.c", "human.c", "i-ring.c", "ialloc.c", "imaxtostr.c",
    "inttostr.c", "offtostr.c", "uinttostr.c", "umaxtostr.c",
    "linebuffer.c", "localcharset.c", "long-options.c", "malloca.c",
    "mbchar.c", "mbsalign.c", "mbslen.c", "mbswidth.c", "memcasecmp.c",
    "memchr2.c", "memcmp2.c", "memcoll.c", "mkancesdirs.c", "mkdir-p.c",
    "modechange.c", "mpsort.c", "nproc.c", "open-safer.c", "openat-die.c",
    "openat-safer.c", "opendir-safer.c", "physmem.c", "pipe-safer.c",
    "posixtm.c", "posixver.c", "progname.c", "propername-lite.c",
    "propername.c", "quote.c", "quotearg.c", "rand-isaac.c", "randint.c",
    "randperm.c", "randread.c", "read-file.c", "readtokens.c",
    "readtokens0.c", "renameatu.c", "root-dev-ino.c", "safe-read.c",
    "safe-write.c", "same.c", "save-cwd.c", "savedir.c", "savewd.c",
    "set-permissions.c", "get-permissions.c", "acl-errno-valid.c",
    "acl-internal.c", "file-has-acl.c", "sig2str.c", "stat-time.c",
    "stdlib.c", "strintcmp.c", "stripslash.c", "strnumcmp.c",
    "targetdir.c", "tempname.c", "timespec.c", "trim.c", "u64.c",
    "unicodeio.c", "unistd.c", "unlinkdir.c", "utimens.c",
    "version-etc-fsf.c", "version-etc.c", "write-any-file.c",
    "xalignalloc.c", "xalloc-die.c", "xdectoint.c", "xfreopen.c",
    "xfts.c", "xgetcwd.c", "xmalloc.c", "xmemcoll.c", "xmemdup0.c",
    "xnanosleep.c", "xreadlink.c", "xsize.c", "xstrndup.c", "xstrtod.c",
    "xstrtol-error.c", "xstrtol.c", "xstrtoul.c", "xstrtoumax.c",
    "xvasprintf.c", "xasprintf.c", "yesno.c",
    "md5.c", "md5-stream.c", "sha1.c", "sha1-stream.c",
    "sha256.c", "sha256-stream.c", "sha512.c", "sha512-stream.c",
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
            local ver = tostring(ctx.version or "9.6")
            atomic.check_version_range(ctx.name, ver, "8.30.0", "11.99.99")

            local srcDir = recipe.acquire_source(ctx)
            local pmRaw = yaml.parse(assert(fs.read(util.join(ctx.port_dir, "..", "platform_macros.yaml")))) or {}
            local macros = atomic.resolve_platform_macros(pmRaw.macros or {}, prof)
            macros.VERSION = '"' .. ver .. '"'
            macros.PACKAGE_VERSION = '"' .. ver .. '"'
            macros.PACKAGE_STRING = '"GNU coreutils ' .. ver .. '"'

            local privDir = util.join(ctx.prefix, "share", "coreutils-internal")
            local libHdrDir = util.join(privDir, "lib")
            local srcHdrDir = util.join(privDir, "src")
            fs.mkdirs(libHdrDir)
            fs.mkdirs(srcHdrDir)
            fs.mkdirs(util.join(ctx.prefix, "include"))

            local cfgPath = util.join(privDir, "config.h")
            atomic.render_config_h({ output = cfgPath, macros = macros, guard = "GCPKG_GNU_COREUTILS_CONFIG_H" })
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
#define DEFAULT_POSIX2_VERSION 200809
]]
            fs.write(cfgPath, (fs.read(cfgPath) or "") .. "\n" .. cfgExtra)

            local finalPref = (ctx.final_prefix or ctx.logical_prefix or "/usr/local"):gsub("\\", "/")
            fs.write(util.join(libHdrDir, "configmake.h"), string.format([[
#define PREFIX "%s"
#define LOCALEDIR "%s/share/locale"
#define LIBDIR "%s/lib"
#define PKGDATADIR "%s/share/coreutils"
]], finalPref, finalPref, finalPref, finalPref))
            fs.write(util.join(srcHdrDir, "version.h"), string.format('extern char const *Version;\n#define VERSION "%s"\n', ver))
            fs.write(util.join(srcHdrDir, "version.c"), string.format('#include <config.h>\n#include "version.h"\nchar const *Version = "%s";\n', ver))

            for _, pair in ipairs({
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
                package = "gnu_coreutils_config",
                target = "GNUCoreutils::config",
                version = ver,
                kind = "INTERFACE",
                artifact_key = ctx.key,
            })
            return {
                includes = { privDir, libHdrDir, srcHdrDir },
                libdirs = {},
                libs = {},
                cmake_package = "gnu_coreutils_config",
                cmake_target = "GNUCoreutils::config",
            }
        end,
    }
end

function M.gnulib_min()
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "9.6")
            atomic.check_version_range(ctx.name, ver, "8.30.0", "11.99.99")

            local cfgDep = assert(ctx.dep("ports/coreutils--gnu/config"), "missing ports/coreutils--gnu/config")
            local srcDir = recipe.acquire_source(ctx)
            local libDir = util.join(srcDir, "lib")
            local privDir = util.join(cfgDep.prefix, "share", "coreutils-internal")

            local sources = { util.join(privDir, "src", "version.c") }
            for _, fn in ipairs(GNULIB_MIN_FILES) do
                local p = util.join(libDir, fn)
                if fs.isfile(p) then sources[#sources + 1] = p end
            end
            if prof.libc ~= "glibc" then
                for _, fn in ipairs({ "error.c", "rawmemchr.c", "strchrnul.c", "mempcpy.c", "memrchr.c" }) do
                    local p = util.join(libDir, fn)
                    if fs.isfile(p) then sources[#sources + 1] = p end
                end
            end
            assert(#sources > 1, "coreutils--gnu/gnulib-min: resolved 0 lib/*.c files")

            fs.mkdirs(util.join(ctx.prefix, "include"))
            atomic.build_atomic_lib(ctx, {
                lib_name = "coreutils_gnulib",
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = { privDir, util.join(privDir, "lib"), util.join(privDir, "src"), libDir },
                defines = { "HAVE_CONFIG_H", "_GNU_SOURCE" },
            })
            local names = atomic.shared_lib_names("coreutils_gnulib", ver, "0", prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "gnu_coreutils_gnulib",
                target = "GNUCoreutils::gnulib",
                version = ver,
                kind = "STATIC",
                location = "lib/" .. names.static,
                artifact_key = ctx.key,
            })
            return {
                linkage = "static",
                includes = { privDir, util.join(privDir, "lib") },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "coreutils_gnulib" },
                cmake_package = "gnu_coreutils_gnulib",
                cmake_target = "GNUCoreutils::gnulib",
            }
        end,
    }
end

function M.tool(spec)
    assert(type(spec) == "table" and spec.tool_name and spec.sources, "coreutils--gnu/_common: missing tool spec")
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            if ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
            end
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                return ctx.use("plugins/recipe").install_channel(ctx)
            end

            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "9.6")
            atomic.check_version_range(ctx.name, ver, "8.30.0", "11.99.99")

            local cfgDep = assert(ctx.dep("ports/coreutils--gnu/config"), "missing ports/coreutils--gnu/config")
            local gnuDep = assert(ctx.dep("ports/coreutils--gnu/gnulib-min"), "missing ports/coreutils--gnu/gnulib-min")
            local srcDir = recipe.acquire_source(ctx)
            local privDir = util.join(cfgDep.prefix, "share", "coreutils-internal")

            local sources = {}
            local patchByRel = {}
            for _, ps in ipairs(spec.patch_sources or {}) do
                patchByRel[ps.rel] = ps
            end
            for _, rel in ipairs(spec.sources) do
                local p = util.join(srcDir, rel)
                assert(fs.isfile(p), "coreutils--gnu/" .. spec.tool_name .. ": missing " .. rel)
                if patchByRel[rel] then
                    local dstP = util.join(ctx.build_dir, "patched_src", rel)
                    atomic.patch_file_anchors(p, dstP, patchByRel[rel].rules, {
                        port = "ports/coreutils--gnu/" .. spec.tool_name,
                    })
                    sources[#sources + 1] = dstP
                else
                    sources[#sources + 1] = p
                end
            end
            for _, rel in ipairs(spec.optional_sources or {}) do
                local p = util.join(srcDir, rel)
                if fs.isfile(p) then
                    sources[#sources + 1] = p
                end
            end

            local defs = { "HAVE_CONFIG_H", "_GNU_SOURCE" }
            for _, d in ipairs(spec.defines or {}) do defs[#defs + 1] = d end

            local incDirs = {
                privDir,
                util.join(privDir, "src"),
                util.join(privDir, "lib"),
                util.join(srcDir, "src"),
                util.join(srcDir, "lib"),
            }
            local linkLibs = {
                assert(atomic.find_dep_lib(gnuDep, { "coreutils_gnulib" }, { static_only = true }), "missing coreutils_gnulib"),
            }
            local depKeys = {}
            for _, ed in ipairs(spec.extra_deps or {}) do
                local d = assert(ctx.dep(ed.id), "coreutils--gnu/" .. spec.tool_name .. ": missing dependency " .. ed.id)
                if ed.include ~= false then
                    if type(d.includes) == "table" and #d.includes > 0 then
                        for _, idir in ipairs(d.includes) do incDirs[#incDirs + 1] = idir end
                    elseif d.prefix then
                        incDirs[#incDirs + 1] = util.join(d.prefix, "include")
                    end
                end
                if ed.lib then
                    local lp = assert(atomic.find_dep_lib(d, { ed.lib }, { static_only = ed.static_only }),
                        "coreutils--gnu/" .. spec.tool_name .. ": missing lib " .. ed.lib .. " in " .. ed.id)
                    linkLibs[#linkLibs + 1] = lp
                    if d.key then depKeys[#depKeys + 1] = d.key end
                end
            end
            if prof.posix and prof.os ~= "macos" then
                linkLibs[#linkLibs + 1] = "pthread"
                linkLibs[#linkLibs + 1] = "m"
            end

            atomic.build_atomic_exe(ctx, {
                exe_name = spec.tool_name,
                sources = sources,
                include_dirs = incDirs,
                defines = defs,
                link_libs = linkLibs,
                dep_keys = depKeys,
            })
            return { binaries = { util.join(ctx.prefix, "bin") }, exports_link_artifacts = false }
        end,
    }
end

return M
