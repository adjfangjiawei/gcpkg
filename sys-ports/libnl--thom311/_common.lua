-- Unified Lightweight Atomic Build Engine for `sys-ports/libnl--thom311/*` (Boundary #48).
-- Direct `plugins/systems/cc` compilation with static `defs.h` + `version.h`:
-- ZERO 3x Autotools, ZERO `post_install` sibling deletion!
local util = require("gcpkg.util")

local M = {}

local function collect_c(fs, dir, recursive)
    local out = {}
    if not fs.isdir(dir) then return out end
    if recursive then
        for _, rel in ipairs(fs.walk_files(dir) or {}) do
            if rel:match("%.c$") then out[#out + 1] = util.join(dir, rel) end
        end
    else
        for _, fn in ipairs(fs.listdir(dir) or {}) do
            if fn:match("%.c$") then out[#out + 1] = util.join(dir, fn) end
        end
    end
    table.sort(out)
    return out
end

function M.library(spec)
    assert(type(spec) == "table" and spec.lib_name, "libnl/_common.lua: missing lib_name")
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

            local ver = tostring(ctx.version or "3.11.0")
            local maj, min, pat = ver:match("^(%d+)%.(%d+)%.(%d+)")
            maj = maj or "3"; min = min or "11"; pat = pat or "0"
            local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
                scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
                cache_dir = ctx.cache_dir, port_dir = ctx.port_dir, log = ctx.log,
            })

            local cfgDir = util.join(ctx.build_dir, "cfg")
            fs.mkdirs(util.join(cfgDir, "netlink"))
            fs.write(util.join(cfgDir, "defs.h"), string.format([[
#pragma once
#define PACKAGE_VERSION "%s"
#define SYSCONFDIR "/etc/libnl"
#define HAVE_DLFCN_H 1
#define HAVE_STDINT_H 1
#define HAVE_UNISTD_H 1
#define HAVE_STRERROR_L 1
#define NL_DEBUG 1
]], ver))
            local verIn = util.join(srcDir, "include", "netlink", "version.h.in")
            if fs.isfile(verIn) then
                atomic.render_config_h({
                    template = verIn,
                    macros = {
                        PACKAGE_STRING = "libnl " .. ver,
                        PACKAGE_VERSION = ver,
                        MAJ_VERSION = maj, MIN_VERSION = min, MIC_VERSION = pat,
                        LT_CURRENT = "226", LT_REVISION = "0", LT_AGE = "26",
                    },
                    output = util.join(cfgDir, "netlink", "version.h"),
                })
            end

            local sources = collect_c(fs, util.join(srcDir, spec.src_dir), spec.recursive == true)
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
            local incRoot = util.join(ctx.prefix, "include", "libnl3")
            fs.mkdirs(libDir)
            fs.mkdirs(incRoot)

            local libNames = atomic.shared_lib_names(spec.lib_name, "200.26.0", "200", prof.os)
            local ccOpts = {
                sources = sources,
                includes = util.uniq(util.concat({
                    cfgDir, util.join(srcDir, "include"), util.join(srcDir, "lib"), util.join(srcDir, spec.src_dir),
                }, depIncs)),
                defines = { "_GNU_SOURCE", "HAVE_CONFIG_H", 'SYSCONFDIR="/etc/libnl"' },
                flags = { "-std=gnu11", "-O2" },
                pic = true,
                libdirs = util.uniq(depLibDirs),
                libs = util.uniq(util.concat(depLibs, (prof.posix and prof.os ~= "macos") and { "pthread", "m" } or {})),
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
                local dstH = util.join(incRoot, h.dst)
                if fs.isdir(srcH) then fs.copy_tree(srcH, dstH)
                elseif fs.isfile(srcH) then fs.mkdirs(util.dirname(dstH)); fs.copy(srcH, dstH) end
            end
            if spec.install_version_h and fs.isfile(util.join(cfgDir, "netlink", "version.h")) then
                fs.mkdirs(util.join(incRoot, "netlink"))
                fs.copy(util.join(cfgDir, "netlink", "version.h"), util.join(incRoot, "netlink", "version.h"))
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
                description = spec.description or ("libnl3 " .. spec.lib_name),
                version = ver,
                requires = util.uniq(pcReqs),
                libs = { "-l" .. spec.lib_name },
                cflags = { "-I${includedir}/libnl3" },
            })
            return {
                linkage = isShared and "shared" or "static",
                includes = { incRoot, util.join(ctx.prefix, "include") },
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
