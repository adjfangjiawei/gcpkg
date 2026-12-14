-- Unified Lightweight Atomic Build Engine for `sys-ports/elfutils--sourceware/*` (Boundary #48).
-- Direct `plugins/systems/cc` compilation of `libelf` and `libdw`:
-- ZERO 2x Autotools, ZERO `post_install` sibling deletion!
local util = require("gcpkg.util")

local M = {}

local function collect_c(fs, dirs, excludes)
    local ex = {}
    for _, e in ipairs(excludes or {}) do ex[e] = true end
    local out = {}
    for _, d in ipairs(dirs or {}) do
        if fs.isdir(d) then
            for _, fn in ipairs(fs.listdir(d) or {}) do
                if fn:match("%.c$") and not ex[fn] then
                    out[#out + 1] = util.join(d, fn)
                end
            end
        end
    end
    table.sort(out)
    return out
end

function M.library(spec)
    assert(type(spec) == "table" and spec.lib_name, "elfutils/_common.lua: missing lib_name")
    return {
        resolve_inputs = M.resolve_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local ccSys = ctx.use("plugins/systems/cc")
            local acq = ctx.use("plugins/acquire/source-acquire")
            local prof = tc.target_profile(ctx.target_facts)

            local ver = tostring(ctx.version or "0.192")
            local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
                scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
                cache_dir = ctx.cache_dir, port_dir = ctx.port_dir, log = ctx.log,
            })

            local cfgDir = util.join(ctx.build_dir, "cfg")
            fs.mkdirs(cfgDir)
            fs.write(util.join(cfgDir, "config.h"), string.format([[
#pragma once
#define PACKAGE_NAME "elfutils"
#define PACKAGE_VERSION "%s"
#define PACKAGE_STRING "elfutils %s"
#define PACKAGE_URL "http://elfutils.org/"
#define USE_ZLIB 1
#define USE_ZSTD %d
#define HAVE_DECL_MEMPCPY 1
#define HAVE_DECL_POWEROF2 1
#define HAVE_DECL_RAWMEMCHR 1
#define HAVE_DECL_REALLOCARRAY 1
#define HAVE_DECL_STRERROR_R 1
#define HAVE_ERROR_H 1
#define HAVE_ERR_H 1
#define HAVE_SYS_USER_REGS 1
#define HAVE_PROCESS_VM_READV 1
#define USE_LOCKS 1
#include <eu-config.h>
]], ver, ver, ctx.dep("ports/zstd--facebook") and 1 or 0))

            local srcDirs = {}
            for _, rel in ipairs(spec.src_dirs or {}) do srcDirs[#srcDirs + 1] = util.join(srcDir, rel) end
            local sources = collect_c(fs, srcDirs, spec.exclude_sources)

            local depIncs, depLibDirs, depLibs, depKeys, findDeps, pcReqs = {}, {}, {}, {}, {}, {}
            for _, dm in ipairs(ctx.deps() or {}) do
                if dm.exports_link_artifacts ~= false then
                    for _, d in ipairs(dm.includes or {}) do depIncs[#depIncs + 1] = d end
                    for _, d in ipairs(dm.libdirs or {}) do depLibDirs[#depLibDirs + 1] = d end
                    for _, l in ipairs(dm.libs or {}) do depLibs[#depLibs + 1] = l end
                    if dm.key then depKeys[#depKeys + 1] = dm.key end
                    if dm.cmake_package and dm.cmake_target and dm.key then
                        findDeps[#findDeps + 1] = { package = dm.cmake_package, target = dm.cmake_target, key = dm.key }
                    end
                    if dm.pc_name then pcReqs[#pcReqs + 1] = dm.pc_name end
                end
            end

            local isShared = (ctx.features and ctx.features.shared == true)
            local libDir = util.join(ctx.prefix, "lib")
            local incDir = util.join(ctx.prefix, "include")
            fs.mkdirs(libDir)
            fs.mkdirs(incDir)

            local libNames = atomic.shared_lib_names(spec.lib_name, "1." .. ver:gsub("^0%.", ""), "1", prof.os)
            local incs = { cfgDir, util.join(srcDir, "lib"), util.join(srcDir, "libelf"), util.join(srcDir, "libdw"), util.join(srcDir, "libdwelf"), util.join(srcDir, "libdwfl"), util.join(srcDir, "libebl") }
            local ccOpts = {
                sources = sources,
                includes = util.uniq(util.concat(incs, depIncs)),
                defines = { "_GNU_SOURCE", "HAVE_CONFIG_H", "IS_IN_" .. spec.lib_name:upper() },
                flags = { "-std=gnu99", "-O2" },
                pic = true,
                libdirs = util.uniq(depLibDirs),
                libs = util.uniq(util.concat(depLibs, (prof.posix and prof.os ~= "macos") and { "pthread", "dl" } or {})),
                cwd = srcDir,
                build_dir = ctx.build_dir,
                exec = ctx.exec,
                env = ctx.env,
                log = ctx.log,
            }
            if isShared then
                ccOpts.output = util.join(libDir, libNames.real)
                ccOpts.soname = libNames.soname
                ccOpts.rpaths = atomic.rpath_for_deps(prof, depKeys)
                ccSys.shared_lib(ccOpts)
                if libNames.soname ~= libNames.real then fs.symlink(libNames.real, util.join(libDir, libNames.soname)) end
                if libNames.link ~= libNames.soname then fs.symlink(libNames.soname, util.join(libDir, libNames.link)) end
            else
                ccOpts.output = util.join(libDir, libNames.static)
                ccSys.static_lib(ccOpts)
            end

            for _, h in ipairs(spec.install_headers or {}) do
                local srcH = util.join(srcDir, h.src)
                local dstH = util.join(incDir, h.dst)
                if fs.isfile(srcH) then
                    fs.mkdirs(util.dirname(dstH))
                    fs.copy(srcH, dstH)
                end
            end

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = spec.cmake_package,
                target = spec.cmake_target,
                version = ver,
                kind = isShared and "SHARED" or "STATIC",
                location = "lib/" .. (isShared and libNames.real or libNames.static),
                soname = isShared and libNames.soname or nil,
                find_deps = findDeps,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = spec.pc_name,
                description = spec.description or ("elfutils " .. spec.lib_name),
                version = ver,
                requires = util.uniq(pcReqs),
                libs = { "-l" .. spec.lib_name },
            })
            return {
                linkage = isShared and "shared" or "static",
                includes = { incDir },
                libdirs = { libDir },
                libs = { spec.lib_name },
                cmake_package = spec.cmake_package,
                cmake_target = spec.cmake_target,
                pc_name = spec.pc_name,
            }
        end,
    }
end

function M.resolve_inputs(ctx)
    if ctx.has and ctx.has("plugins/recipe") then
        return ctx.use("plugins/recipe").resolve_inputs(ctx)
    end
end

return M
