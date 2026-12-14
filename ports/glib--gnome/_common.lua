-- Unified Lightweight Atomic Build Engine for `ports/glib--gnome/*` (Boundary #48).
-- Architecture: `core` (libglib-2.0) -> `gmodule` (4 .c files) -> `gobject` -> `gio` via lightweight CMake.
-- ZERO 4x giant Meson, ZERO `post_install` sibling deletion!
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local function write_glibconfig_h(fs, outPath, prof, maj, min, mic)
    local is64 = (tonumber(prof.bits) or 64) == 64
    local bigEnd = (prof.endian == "big")
    local isWin = (prof.os == "windows")
    fs.mkdirs(util.dirname(outPath))
    fs.write(outPath, string.format([[
#ifndef __GLIBCONFIG_H__
#define __GLIBCONFIG_H__
#include <glib/gmacros.h>
#include <limits.h>
#include <float.h>
#define GLIB_MAJOR_VERSION %d
#define GLIB_MINOR_VERSION %d
#define GLIB_MICRO_VERSION %d
#define GLIB_SIZEOF_VOID_P %d
#define GLIB_SIZEOF_LONG %d
#define GLIB_SIZEOF_SIZE_T %d
#define GLIB_SIZEOF_SSIZE_T %d
typedef signed char gint8;
typedef unsigned char guint8;
typedef signed short gint16;
typedef unsigned short guint16;
typedef signed int gint32;
typedef unsigned int guint32;
typedef signed %s gint64;
typedef unsigned %s guint64;
typedef signed %s gssize;
typedef unsigned %s gsize;
typedef gint64 goffset;
typedef signed %s gintptr;
typedef unsigned %s guintptr;
#define G_GINT64_CONSTANT(val) (val##%s)
#define G_GUINT64_CONSTANT(val) (val##U%s)
#define G_GINT64_MODIFIER "%s"
#define G_GINT64_FORMAT "%sd"
#define G_GUINT64_FORMAT "%su"
#define G_GSIZE_MODIFIER "%s"
#define G_GSSIZE_MODIFIER "%s"
#define G_GSIZE_FORMAT "%su"
#define G_GSSIZE_FORMAT "%sd"
#define G_BYTE_ORDER %s
#define G_OS_%s 1
#define G_THREADS_ENABLED 1
#define G_THREADS_IMPL_%s 1
#define G_MODULE_SUFFIX "%s"
#endif
]], maj, min, mic,
    is64 and 8 or 4, is64 and 8 or 4, is64 and 8 or 4, is64 and 8 or 4,
    is64 and "long" or "long long", is64 and "long" or "long long",
    is64 and "long" or "int", is64 and "long" or "int",
    is64 and "long" or "int", is64 and "long" or "int",
    is64 and "L" or "LL", is64 and "L" or "LL",
    is64 and "l" or "ll", is64 and "l" or "ll", is64 and "l" or "ll",
    is64 and "l" or "", is64 and "l" or "", is64 and "l" or "", is64 and "l" or "",
    bigEnd and "G_BIG_ENDIAN" or "G_LITTLE_ENDIAN",
    isWin and "WIN32" or "UNIX",
    isWin and "WIN32" or "POSIX",
    (prof.os == "macos") and "dylib" or (isWin and "dll" or "so")))
end

local function collect_c(fs, dirs, excludes, isWin)
    local ex = {}
    for _, e in ipairs(excludes or {}) do ex[e] = true end
    local out = {}
    for _, d in ipairs(dirs or {}) do
        if fs.isdir(d) then
            for _, rel in ipairs(fs.walk_files(d) or {}) do
                local bn = util.basename(rel)
                if rel:match("%.c$") and not ex[rel] and not ex[bn]
                    and not rel:match("tests/") and not bn:match("^test") and not bn:match("fuzz")
                    and (isWin or not bn:match("win32")) and (not isWin or not bn:match("unix")) then
                    out[#out + 1] = util.join(d, rel)
                end
            end
        end
    end
    table.sort(out)
    return out
end

function M.library(spec)
    assert(type(spec) == "table" and spec.lib_name, "glib/_common.lua: missing lib_name")
    return {
        resolve_inputs = M.resolve_inputs,
        build = function(ctx)
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local ch = ctx.use(ctx.mode_def.channel.provider)
                local fn = ch.install or ch.install_pkg
                return fn(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            end

            local fs = ctx.fs
            local famDir = util.dirname(ctx.port_dir)
            local doc = yaml.parse(fs.read(util.join(famDir, "platform_macros.yaml")) or "") or {}
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local acq = ctx.use("plugins/acquire/source-acquire")
            local cmakeSys = ctx.use("plugins/systems/cmake")
            local prof = tc.target_profile(ctx.target_facts)

            local ver = tostring(ctx.version or (doc.release and doc.release.version) or "2.90.1")
            local maj, min, mic = ver:match("^(%d+)%.(%d+)%.(%d+)")
            maj = tonumber(maj) or 2; min = tonumber(min) or 90; mic = tonumber(mic) or 1

            local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
                scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
                cache_dir = ctx.cache_dir, port_dir = ctx.port_dir, log = ctx.log,
            })

            local tcEnv = tc.build_env(ctx)
            ctx.env = util.merge(ctx.env or {}, tcEnv, { PATH = (ctx.env and ctx.env.PATH) or tcEnv.PATH })

            local cfgDir = util.join(ctx.build_dir, "cfg")
            fs.mkdirs(cfgDir)
            local resolved = atomic.resolve_platform_macros(doc.macros, prof, {
                GLIB_MAJOR_VERSION = maj, GLIB_MINOR_VERSION = min, GLIB_MICRO_VERSION = mic,
                PACKAGE_VERSION = '"' .. ver .. '"',
            })
            atomic.render_config_h({ macros = resolved, output = util.join(cfgDir, "config.h"), guard = "GLIB_CONFIG_H" })
            write_glibconfig_h(fs, util.join(cfgDir, "glibconfig.h"), prof, maj, min, mic)

            local srcDirs = {}
            for _, rel in ipairs(spec.src_dirs or {}) do srcDirs[#srcDirs + 1] = util.join(srcDir, rel) end
            local sources = collect_c(fs, srcDirs, spec.exclude_sources, prof.os == "windows")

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
            local rpathCmake = table.concat(atomic.rpath_for_deps(prof, depKeys), ";")
            local incDirs = util.uniq(util.concat({
                cfgDir, srcDir, util.join(srcDir, "glib"), util.join(srcDir, "gmodule"),
                util.join(srcDir, "gobject"), util.join(srcDir, "gio"),
            }, depIncs))

            local cmakeWork = util.join(ctx.build_dir, "atomic-cmake")
            local cmakeBuild = util.join(ctx.build_dir, "atomic-build")
            fs.mkdirs(cmakeWork)
            fs.mkdirs(cmakeBuild)

            local function esc(p) return tostring(p):gsub("\\", "/") end
            local srcLines, incLines, ldLines, libLines = {}, {}, {}, {}
            for _, s in ipairs(sources) do srcLines[#srcLines + 1] = '  "' .. esc(s) .. '"' end
            for _, d in ipairs(incDirs) do incLines[#incLines + 1] = '  "' .. esc(d) .. '"' end
            for _, d in ipairs(util.uniq(depLibDirs)) do ldLines[#ldLines + 1] = '  "' .. esc(d) .. '"' end
            for i = #depLibs, 1, -1 do libLines[#libLines + 1] = "  " .. depLibs[i] end
            if prof.posix and prof.os ~= "macos" then
                libLines[#libLines + 1] = "  pthread"
                libLines[#libLines + 1] = "  dl"
                libLines[#libLines + 1] = "  m"
            end

            local defs = util.concat({ "HAVE_CONFIG_H", "_GNU_SOURCE", "G_LOG_DOMAIN=\"" .. (spec.log_domain or "GLib") .. "\"" }, spec.defines or {})
            local cm = {
                "cmake_minimum_required(VERSION 3.20)",
                string.format("project(%s VERSION %s LANGUAGES C)", spec.lib_name:gsub("[^%w_]", "_"), ver),
                "set(CMAKE_C_STANDARD 11)",
                "set(CMAKE_POSITION_INDEPENDENT_CODE ON)",
                "set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)",
                "set(CMAKE_BUILD_RPATH_USE_ORIGIN ON)",
                "add_library(" .. spec.lib_name .. " " .. (isShared and "SHARED" or "STATIC") .. "\n" .. table.concat(srcLines, "\n") .. "\n)",
                string.format('set_target_properties(%s PROPERTIES VERSION "%s" SOVERSION "0" INSTALL_RPATH "%s")', spec.lib_name, ver, rpathCmake),
                "target_include_directories(" .. spec.lib_name .. " PRIVATE\n" .. table.concat(incLines, "\n") .. "\n)",
                "target_compile_definitions(" .. spec.lib_name .. " PRIVATE " .. table.concat(defs, " ") .. ")",
            }
            if #ldLines > 0 then cm[#cm + 1] = "target_link_directories(" .. spec.lib_name .. " PRIVATE\n" .. table.concat(ldLines, "\n") .. "\n)" end
            if #libLines > 0 then cm[#cm + 1] = "target_link_libraries(" .. spec.lib_name .. " PRIVATE\n" .. table.concat(libLines, "\n") .. "\n)" end
            cm[#cm + 1] = "install(TARGETS " .. spec.lib_name .. " ARCHIVE DESTINATION lib LIBRARY DESTINATION lib RUNTIME DESTINATION bin)"
            fs.write(util.join(cmakeWork, "CMakeLists.txt"), table.concat(cm, "\n") .. "\n")

            cmakeSys.all({
                src = cmakeWork, build_dir = cmakeBuild, prefix = ctx.prefix,
                exec = ctx.exec, ctx_dep = ctx.dep, host_facts = ctx.host_facts,
                profile = prof, env = ctx.env, log = ctx.log, jobs = ctx.jobs,
                defines = { CMAKE_BUILD_TYPE = "Release", BUILD_SHARED_LIBS = isShared and "ON" or "OFF" },
            })

            local incGlib = util.join(ctx.prefix, "include", "glib-2.0")
            local libIncGlib = util.join(ctx.prefix, "lib", "glib-2.0", "include")
            fs.mkdirs(incGlib)
            for _, hdr in ipairs(spec.install_headers or {}) do
                local s = util.join(srcDir, hdr.src)
                local d = util.join(incGlib, hdr.dst)
                if fs.isdir(s) then fs.copy_tree(s, d)
                elseif fs.isfile(s) then fs.mkdirs(util.dirname(d)); fs.copy(s, d) end
            end
            if spec.install_glibconfig then
                fs.mkdirs(libIncGlib)
                fs.copy(util.join(cfgDir, "glibconfig.h"), util.join(libIncGlib, "glibconfig.h"))
            end

            local libNames = atomic.shared_lib_names(spec.lib_name, ver, "0", prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix, package = spec.cmake_package, target = spec.cmake_target,
                version = ver, kind = isShared and "SHARED" or "STATIC",
                location = "lib/" .. (isShared and libNames.real or libNames.static),
                soname = isShared and libNames.soname or nil,
                find_deps = findDeps,
            })
            atomic.write_pc({
                prefix = ctx.prefix, name = spec.pc_name,
                description = spec.description or ("GLib " .. spec.lib_name),
                version = ver, requires = util.uniq(pcReqs),
                libs = { "-l" .. spec.lib_name },
                cflags = spec.install_glibconfig and { "-I${includedir}/glib-2.0", "-I${libdir}/glib-2.0/include" } or { "-I${includedir}/glib-2.0" },
            })
            local expIncs = { util.join(ctx.prefix, "include"), incGlib }
            if spec.install_glibconfig then expIncs[#expIncs + 1] = libIncGlib end
            return {
                linkage = isShared and "shared" or "static",
                includes = expIncs,
                libdirs = { util.join(ctx.prefix, "lib") },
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
