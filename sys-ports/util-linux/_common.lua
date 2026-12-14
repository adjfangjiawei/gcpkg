-- Unified Lightweight Atomic Build Engine for `sys-ports/util-linux/*` (Boundary #48).
-- Compiles each library (`libuuid`, `libblkid`, `libmount`, `libfdisk`, `libsmartcols`)
-- directly via `plugins/systems/cc` with layered `platform_macros.yaml` -> `config.h`:
-- ZERO 149s Autotools, ZERO Meson, ZERO `post_install` sibling deletion!
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local function collect_c_files(fs, dir, excludes)
    local ex = {}
    for _, e in ipairs(excludes or {}) do ex[e] = true end
    local out = {}
    if not fs.isdir(dir) then return out end
    for _, rel in ipairs(fs.walk_files(dir) or {}) do
        local base = util.basename(rel)
        if rel:match("%.c$") and not ex[rel] and not ex[base]
            and not base:match("^test_") and not base:match("_test%.c$") and not base:match("^sample%-") then
            out[#out + 1] = util.join(dir, rel)
        end
    end
    table.sort(out)
    return out
end

function M.library(spec)
    assert(type(spec) == "table" and spec.lib_name, "util-linux/_common.lua: missing lib_name")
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
            local ccSys = ctx.use("plugins/systems/cc")
            local acq = ctx.use("plugins/acquire/source-acquire")
            local prof = tc.target_profile(ctx.target_facts)

            local ver = tostring(ctx.version or (doc.release and doc.release.version) or "2.40.2")
            local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
                scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
                cache_dir = ctx.cache_dir,
                port_dir = ctx.port_dir,
                log = ctx.log,
            })

            local cfgDir = util.join(ctx.build_dir, "cfg")
            fs.mkdirs(cfgDir)
            local macros = atomic.resolve_platform_macros(doc.macros, prof, {
                PACKAGE_VERSION = '"' .. ver .. '"',
                PACKAGE_STRING = '"util-linux ' .. ver .. '"',
                LIBUUID_VERSION = '"' .. ver .. '"',
                LIBBLKID_VERSION = '"' .. ver .. '"',
                LIBMOUNT_VERSION = '"' .. ver .. '"',
                LIBFDISK_VERSION = '"' .. ver .. '"',
                LIBSMARTCOLS_VERSION = '"' .. ver .. '"',
            })
            atomic.render_config_h({ macros = macros, output = util.join(cfgDir, "config.h"), guard = "UTIL_LINUX_CONFIG_H" })

            -- Expand any component `.h.in` header template (e.g. `libblkid/src/blkid.h.in` -> `blkid.h`)
            local genHdrDir = util.join(cfgDir, "gen-include")
            fs.mkdirs(genHdrDir)
            local maj, min, pat = ver:match("^(%d+)%.(%d+)%.(%d+)")
            local hdrMacros = {
                LIBBLKID_VERSION = ver, LIBBLKID_DATE = "2024",
                LIBMOUNT_VERSION = ver, LIBMOUNT_MAJOR_VERSION = maj or "2", LIBMOUNT_MINOR_VERSION = min or "40", LIBMOUNT_PATCH_VERSION = pat or "2",
                LIBFDISK_VERSION = ver, LIBFDISK_MAJOR_VERSION = maj or "2", LIBFDISK_MINOR_VERSION = min or "40", LIBFDISK_PATCH_VERSION = pat or "2",
                LIBSMARTCOLS_VERSION = ver, LIBSMARTCOLS_MAJOR_VERSION = maj or "2", LIBSMARTCOLS_MINOR_VERSION = min or "40", LIBSMARTCOLS_PATCH_VERSION = pat or "2",
            }
            for _, tmpl in ipairs(spec.header_templates or {}) do
                local inPath = util.join(srcDir, tmpl.src)
                if fs.isfile(inPath) then
                    atomic.render_config_h({ template = inPath, macros = hdrMacros, output = util.join(genHdrDir, tmpl.dst) })
                end
            end

            local sources = collect_c_files(fs, util.join(srcDir, spec.src_dir), spec.exclude_sources)
            for _, rel in ipairs(spec.helper_sources or {}) do
                local p = util.join(srcDir, rel)
                if fs.isfile(p) then sources[#sources + 1] = p end
            end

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

            local incDirs = util.uniq(util.concat(
                { cfgDir, genHdrDir, util.join(srcDir, "include"), util.join(srcDir, spec.src_dir) },
                depIncs
            ))
            local isShared = (ctx.features and ctx.features.shared == true)
            local libDir = util.join(ctx.prefix, "lib")
            local incRoot = util.join(ctx.prefix, "include")
            fs.mkdirs(libDir)
            fs.mkdirs(incRoot)

            local libNames = atomic.shared_lib_names(spec.lib_name, spec.sover_full or "1.3.0", spec.sover or "1", prof.os)
            local ccOpts = {
                sources = sources,
                includes = incDirs,
                defines = util.concat({ "HAVE_CONFIG_H", "_GNU_SOURCE" }, spec.defines or {}),
                flags = { "-std=gnu11", "-O2" },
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

            -- Install ONLY this component's public headers
            for _, hdr in ipairs(spec.install_headers or {}) do
                local dst = util.join(incRoot, hdr.dst)
                local gen = util.join(genHdrDir, hdr.dst)
                local raw = util.join(srcDir, hdr.src)
                fs.mkdirs(util.dirname(dst))
                if fs.isfile(gen) then fs.copy(gen, dst)
                elseif fs.isfile(raw) then fs.copy(raw, dst) end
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
                link_libraries = (function()
                    local t = {}
                    for _, fd in ipairs(findDeps) do t[#t + 1] = fd.target end
                    return t
                end)(),
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = spec.pc_name,
                description = spec.description or ("util-linux " .. spec.lib_name),
                version = ver,
                requires = util.uniq(pcReqs),
                libs = { "-l" .. spec.lib_name },
                cflags = spec.pc_cflags or { "-I${includedir}/" .. spec.pc_name },
            })

            local exportedIncs = { incRoot }
            if spec.header_subdir then exportedIncs[#exportedIncs + 1] = util.join(incRoot, spec.header_subdir) end
            return {
                linkage = isShared and "shared" or "static",
                includes = exportedIncs,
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
