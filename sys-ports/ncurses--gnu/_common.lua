-- Unified Lightweight Atomic Build Engine for `sys-ports/ncurses--gnu/*` (Boundary #48).
-- Architecture: L0 `config` -> `tinfo` -> `core` -> `panel` / `menu` / `form` via direct `plugins/systems/cc`.
-- ZERO 5x Autotools, ZERO bare `ln -sf`, ZERO `post_install` sibling deletion!
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local function collect_c(fs, dirs, excludes)
    local ex = {}
    for _, e in ipairs(excludes or {}) do ex[e] = true end
    local out = {}
    for _, d in ipairs(dirs or {}) do
        if fs.isdir(d) then
            for _, fn in ipairs(fs.listdir(d) or {}) do
                if fn:match("%.c$") and not ex[fn] and not fn:match("^make_") and not fn:match("^comp_captab") then
                    out[#out + 1] = util.join(d, fn)
                end
            end
        end
    end
    table.sort(out)
    return out
end

function M.config()
    return {
        resolve_inputs = M.resolve_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local famDir = util.dirname(ctx.port_dir)
            local doc = yaml.parse(fs.read(util.join(famDir, "platform_macros.yaml")) or "") or {}
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)

            local ver = tostring(ctx.version or "6.5")
            local incDir = util.join(ctx.prefix, "include")
            local incW = util.join(incDir, "ncursesw")
            fs.mkdirs(incW)

            local resolved = atomic.resolve_platform_macros(doc.macros, prof, {
                NCURSES_VERSION = '"' .. ver .. '"',
            })
            atomic.render_config_h({ macros = resolved, output = util.join(incDir, "ncurses_cfg.h"), guard = "NCURSES_CFG_H" })
            atomic.render_config_h({ macros = resolved, output = util.join(incW, "ncurses_cfg.h"), guard = "NCURSES_CFG_H" })
            fs.write(util.join(incDir, "ncurses_dll.h"), [[
#ifndef NCURSES_DLL_H_incl
#define NCURSES_DLL_H_incl 1
#define NCURSES_PUBLIC_VAR(name) _nc_##name
#define NCURSES_WRAPPED_VAR(type,name) extern type NCURSES_PUBLIC_VAR(name)(void)
#define NCURSES_EXPORT(type) type
#define NCURSES_EXPORT_VAR(type) type
#define NCURSES_IMPEXP
#define NCURSES_API
#endif
]])
            fs.copy(util.join(incDir, "ncurses_dll.h"), util.join(incW, "ncurses_dll.h"))

            atomic.write_cmake_config({
                prefix = ctx.prefix, package = "NcursesConfig", target = "Ncurses::Config",
                version = ver, kind = "INTERFACE",
            })
            atomic.write_pc({
                prefix = ctx.prefix, name = "ncurses_config", description = "ncurses canonical config headers",
                version = ver, libs = {},
            })
            return {
                includes = { incDir, incW }, libdirs = {}, libs = {},
                cmake_package = "NcursesConfig", cmake_target = "Ncurses::Config", pc_name = "ncurses_config",
            }
        end,
    }
end

function M.library(spec)
    assert(type(spec) == "table" and spec.lib_name, "ncurses/_common.lua: missing lib_name")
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

            local ver = tostring(ctx.version or "6.5")
            local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
                scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
                cache_dir = ctx.cache_dir, port_dir = ctx.port_dir, log = ctx.log,
            })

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
            local incW = util.join(incDir, "ncursesw")
            fs.mkdirs(libDir)
            fs.mkdirs(incW)

            local libNames = atomic.shared_lib_names(spec.lib_name, ver, "6", prof.os)
            local ccOpts = {
                sources = sources,
                includes = util.uniq(util.concat({
                    util.join(srcDir, "include"), util.join(srcDir, "ncurses"),
                    util.join(srcDir, spec.src_dirs[1] or ""),
                }, depIncs)),
                defines = { "_GNU_SOURCE", "HAVE_CONFIG_H", "BUILDING_" .. spec.lib_name:upper() },
                flags = { "-std=gnu99", "-O2" },
                pic = true,
                libdirs = util.uniq(depLibDirs),
                libs = util.uniq(depLibs),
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
                local srcH = util.join(srcDir, h)
                if fs.isfile(srcH) then
                    local bn = util.basename(h)
                    fs.copy(srcH, util.join(incDir, bn))
                    fs.copy(srcH, util.join(incW, bn))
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
                description = spec.description or ("ncurses " .. spec.lib_name),
                version = ver,
                requires = util.uniq(pcReqs),
                libs = { "-l" .. spec.lib_name },
            })
            return {
                linkage = isShared and "shared" or "static",
                includes = { incDir, incW },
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
