-- Unified Lightweight Atomic Build Engine for `sys-ports/wayland--freedesktop/*` (Boundary #48).
-- Direct `plugins/systems/cc` compilation with explicit `@host` `wayland-scanner` codegen:
-- ZERO Meson, ZERO `post_install` sibling deletion, <1s per component!
local util = require("gcpkg.util")

local M = {}

local function write_version_h(fs, outDir, ver)
    local maj, min, pat = tostring(ver or "1.23.1"):match("^(%d+)%.(%d+)%.(%d+)")
    maj = maj or "1"; min = min or "23"; pat = pat or "1"
    fs.mkdirs(outDir)
    fs.write(util.join(outDir, "wayland-version.h"), string.format([[
#ifndef WAYLAND_VERSION_H
#define WAYLAND_VERSION_H
#define WAYLAND_VERSION_MAJOR %s
#define WAYLAND_VERSION_MINOR %s
#define WAYLAND_VERSION_MICRO %s
#define WAYLAND_VERSION "%s.%s.%s"
#endif
]], maj, min, pat, maj, min, pat))
end

local function write_config_h(fs, outDir, prof)
    fs.mkdirs(outDir)
    fs.write(util.join(outDir, "config.h"), string.format([[
#pragma once
#define HAVE_ACCEPT4 1
#define HAVE_MKOSTEMP 1
#define HAVE_POSIX_FALLOCATE %d
#define HAVE_PRCTL %d
#define HAVE_MEMFD_CREATE %d
#define HAVE_SYS_PRCTL_H %d
#define HAVE_STRNDUP 1
]], (prof.kernel == "linux") and 1 or 0,
    (prof.kernel == "linux") and 1 or 0,
    (prof.kernel == "linux") and 1 or 0,
    (prof.kernel == "linux") and 1 or 0))
end

function M.scanner()
    return {
        resolve_inputs = M.resolve_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local ccSys = ctx.use("plugins/systems/cc")
            local acq = ctx.use("plugins/acquire/source-acquire")
            local prof = tc.target_profile(ctx.target_facts)

            local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
                scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
                cache_dir = ctx.cache_dir, port_dir = ctx.port_dir, log = ctx.log,
            })
            local cfgDir = util.join(ctx.build_dir, "cfg")
            write_version_h(fs, cfgDir, ctx.version)
            write_config_h(fs, cfgDir, prof)

            local depIncs, depLibDirs, depLibs, depKeys = {}, {}, {}, {}
            for _, dm in ipairs(ctx.deps() or {}) do
                if dm.exports_link_artifacts ~= false then
                    for _, d in ipairs(dm.includes or {}) do depIncs[#depIncs + 1] = d end
                    for _, d in ipairs(dm.libdirs or {}) do depLibDirs[#depLibDirs + 1] = d end
                    for _, l in ipairs(dm.libs or {}) do depLibs[#depLibs + 1] = l end
                    if dm.key then depKeys[#depKeys + 1] = dm.key end
                end
            end

            local binDir = util.join(ctx.prefix, "bin")
            fs.mkdirs(binDir)
            local exeExt = (prof.os == "windows") and ".exe" or ""
            ccSys.executable {
                sources = {
                    util.join(srcDir, "src", "scanner.c"),
                    util.join(srcDir, "src", "wayland-util.c"),
                    util.join(srcDir, "src", "wayland-os.c"),
                },
                output = util.join(binDir, "wayland-scanner" .. exeExt),
                includes = util.uniq(util.concat({ cfgDir, util.join(srcDir, "src"), srcDir }, depIncs)),
                defines = { "_GNU_SOURCE", "HAVE_CONFIG_H" },
                flags = { "-std=gnu99", "-O2" },
                libdirs = util.uniq(depLibDirs),
                libs = util.uniq(depLibs),
                cwd = srcDir,
                build_dir = ctx.build_dir,
                exec = ctx.exec,
                env = ctx.env,
                log = ctx.log,
            }
            return { binaries = { binDir }, exports_link_artifacts = false }
        end,
    }
end

function M.library(spec)
    assert(type(spec) == "table" and spec.lib_name, "wayland/_common.lua: missing lib_name")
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

            local ver = tostring(ctx.version or "1.23.1")
            local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
                scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
                cache_dir = ctx.cache_dir, port_dir = ctx.port_dir, log = ctx.log,
            })
            local cfgDir = util.join(ctx.build_dir, "cfg")
            write_version_h(fs, cfgDir, ver)
            write_config_h(fs, cfgDir, prof)

            -- Run @host `wayland-scanner` when protocol codegen is requested
            local genSources = {}
            if spec.protocol_kind then
                local scDep = ctx.dep("sys-ports/wayland--freedesktop/scanner")
                assert(scDep and scDep.prefix, "wayland: missing build_dependency sys-ports/wayland--freedesktop/scanner")
                local exeExt = (util.path_sep() == ";") and ".exe" or ""
                local scBin = util.join(scDep.prefix, "bin", "wayland-scanner" .. exeExt)
                local xml = util.join(srcDir, "protocol", "wayland.xml")
                local hdrOut = util.join(cfgDir, "wayland-" .. spec.protocol_kind .. "-protocol.h")
                local cOut = util.join(cfgDir, "wayland-protocol.c")
                ctx.exec({ scBin, spec.protocol_kind .. "-header", xml, hdrOut }, { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
                ctx.exec({ scBin, "private-code", xml, cOut }, { cwd = ctx.build_dir, log = ctx.log, env = ctx.env })
                genSources[#genSources + 1] = cOut
            end

            local sources = {}
            for _, rel in ipairs(spec.sources or {}) do
                local p = util.join(srcDir, rel)
                if fs.isfile(p) then sources[#sources + 1] = p end
            end
            for _, gs in ipairs(genSources) do sources[#sources + 1] = gs end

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

            local libNames = atomic.shared_lib_names(spec.lib_name, spec.sover_full or "0.23.1", spec.sover or "0", prof.os)
            local ccOpts = {
                sources = sources,
                includes = util.uniq(util.concat({ cfgDir, util.join(srcDir, "src"), util.join(srcDir, "cursor"), srcDir }, depIncs)),
                defines = { "_GNU_SOURCE", "HAVE_CONFIG_H" },
                flags = { "-std=gnu99", "-O2" },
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

            for _, rel in ipairs(spec.install_headers or {}) do
                local srcH = util.join(srcDir, rel)
                if fs.isfile(srcH) then fs.copy(srcH, util.join(incDir, util.basename(rel))) end
            end
            fs.copy(util.join(cfgDir, "wayland-version.h"), util.join(incDir, "wayland-version.h"))
            if spec.protocol_kind then
                local gH = util.join(cfgDir, "wayland-" .. spec.protocol_kind .. "-protocol.h")
                if fs.isfile(gH) then fs.copy(gH, util.join(incDir, util.basename(gH))) end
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
                description = spec.description or ("Wayland " .. spec.lib_name),
                version = ver,
                requires = util.uniq(pcReqs),
                libs = { "-l" .. spec.lib_name },
                libs_private = (prof.posix and prof.os ~= "macos") and { "-lpthread", "-lm" } or {},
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
