-- Unified Lightweight Atomic Build Engine for `ports/nghttp2/*` (Redline 6 / §7.3).
-- Architecture (ZERO upstream CMakeLists.txt execution):
--   L0 `ports/nghttp2/config`     : pure-platform `config.h`, rendered `nghttp2ver.h`, public `nghttp2.h` + internal lib headers
--   L1 `ports/nghttp2/hpack`      : HPACK header compression, Huffman codec, buffer & memory primitives
--   L2 `ports/nghttp2/frame`      : HTTP/2 frame serialization, RFC 8941 sfparse, HTTP semantics, options/callbacks
--   L3 `ports/nghttp2/session`    : HTTP/2 stream state machine, priority queues, flow control, rate limiter
--   L4 `ports/nghttp2/libnghttp2` : thin-assembled `libnghttp2.{a,so,dylib}` (ZERO C recompilation!)
--   Root `ports/nghttp2`          : zero-rebuild umbrella meta port
local util = require("gcpkg.util")
local yaml = require("gcpkg.yaml")

local M = {}

local SOURCE_MAP = {
    -- hpack: HPACK/Huffman + core buffers/rcbuf/mem/helper
    ["nghttp2_hd.c"]              = "hpack",
    ["nghttp2_hd_huffman.c"]      = "hpack",
    ["nghttp2_hd_huffman_data.c"] = "hpack",
    ["nghttp2_rcbuf.c"]           = "hpack",
    ["nghttp2_buf.c"]             = "hpack",
    ["nghttp2_mem.c"]             = "hpack",
    ["nghttp2_helper.c"]          = "hpack",
    -- frame: framing, HTTP header validation, RFC 8941 sfparse, extpri, ALPN/NPN, options, callbacks, version
    ["nghttp2_frame.c"]           = "frame",
    ["nghttp2_http.c"]            = "frame",
    ["nghttp2_extpri.c"]          = "frame",
    ["nghttp2_npn.c"]             = "frame",
    ["nghttp2_alpn.c"]            = "frame",
    ["nghttp2_version.c"]         = "frame",
    ["nghttp2_option.c"]          = "frame",
    ["nghttp2_callbacks.c"]       = "frame",
    ["sfparse.c"]                 = "frame",
    -- session: stream state machine, outbound queues, priority queues, hash map, rate limiter, time, debug
    ["nghttp2_session.c"]         = "session",
    ["nghttp2_stream.c"]          = "session",
    ["nghttp2_submit.c"]          = "session",
    ["nghttp2_outbound_item.c"]   = "session",
    ["nghttp2_pq.c"]              = "session",
    ["nghttp2_map.c"]             = "session",
    ["nghttp2_queue.c"]           = "session",
    ["nghttp2_priority_spec.c"]   = "session",
    ["nghttp2_ratelim.c"]         = "session",
    ["nghttp2_time.c"]            = "session",
    ["nghttp2_debug.c"]           = "session",
}

local function resolve_source_inputs(ctx)
    if ctx.mode ~= "source" then return nil end
    return ctx.use("plugins/recipe").resolve_inputs(ctx)
end

local function parse_ver_num(ver)
    local maj, min, pat = tostring(ver or "1.65.0"):match("^(%d+)%.(%d+)%.(%d+)")
    maj, min, pat = tonumber(maj) or 1, tonumber(min) or 65, tonumber(pat) or 0
    return string.format("0x%02x%02x%02x", maj, min, pat)
end

local function collect_atom_sources(fs, libDir, atomName)
    local out = {}
    local files = fs.walk_files(libDir) or {}
    table.sort(files)
    for _, rel in ipairs(files) do
        local norm = rel:gsub("\\", "/")
        if not norm:find("/") and norm:match("%.c$") then
            local owner = SOURCE_MAP[norm]
            if not owner then
                error("E_RECIPE_SOURCE_DRIFT: nghttp2 unclassified upstream source lib/" .. norm)
            end
            if owner == atomName then
                out[#out + 1] = util.join(libDir, norm)
            end
        end
    end
    assert(#out > 0, "nghttp2/" .. atomName .. ": resolved 0 source files in " .. libDir)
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
            local ver = tostring(ctx.version or "1.65.0")
            atomic.check_version_range(ctx.name, ver, "1.0.0", "6.99.99")

            local srcDir = recipe.acquire_source(ctx)
            local pmRaw = yaml.parse(assert(fs.read(util.join(ctx.port_dir, "..", "platform_macros.yaml")))) or {}
            local macros = atomic.resolve_platform_macros(pmRaw.macros or {}, prof)
            macros.PACKAGE_VERSION = '"' .. ver .. '"'

            local incDir = util.join(ctx.prefix, "include")
            local pubDir = util.join(incDir, "nghttp2")
            local privDir = util.join(ctx.prefix, "share", "nghttp2-internal")
            fs.mkdirs(pubDir)
            fs.mkdirs(privDir)

            -- Render pure-platform config.h (with MSVC ssize_t compatibility guard)
            local cfgOut = util.join(privDir, "config.h")
            atomic.render_config_h({ output = cfgOut, macros = macros, guard = "GCPKG_NGHTTP2_CONFIG_H" })
            if prof.os == "windows" then
                fs.write(cfgOut, (fs.read(cfgOut) or "") .. "\n#if defined(_MSC_VER) && !defined(ssize_t)\n#include <BaseTsd.h>\ntypedef SSIZE_T ssize_t;\n#endif\n")
            end

            -- Copy public nghttp2.h and render nghttp2ver.h from nghttp2ver.h.in
            local srcIncDir = util.join(srcDir, "lib", "includes", "nghttp2")
            assert(fs.isfile(util.join(srcIncDir, "nghttp2.h")), "nghttp2/config: missing lib/includes/nghttp2/nghttp2.h")
            fs.copy(util.join(srcIncDir, "nghttp2.h"), util.join(pubDir, "nghttp2.h"))

            local verIn = assert(fs.read(util.join(srcIncDir, "nghttp2ver.h.in")), "nghttp2/config: missing nghttp2ver.h.in")
            local verOut = verIn
                :gsub("@PACKAGE_VERSION@", ver)
                :gsub("@PACKAGE_VERSION_NUM@", parse_ver_num(ver))
            fs.write(util.join(pubDir, "nghttp2ver.h"), verOut)

            -- Install internal lib/*.h headers so downstream atoms never touch unowned headers
            local srcLibDir = util.join(srcDir, "lib")
            for _, rel in ipairs(fs.walk_files(srcLibDir) or {}) do
                local norm = rel:gsub("\\", "/")
                if not norm:find("/") and norm:match("%.h$") then
                    fs.copy(util.join(srcLibDir, norm), util.join(privDir, norm))
                end
            end

            local lic = util.join(srcDir, "COPYING")
            if fs.isfile(lic) then
                fs.mkdirs(util.join(ctx.prefix, "share", "doc", "nghttp2"))
                fs.copy(lic, util.join(ctx.prefix, "share", "doc", "nghttp2", "COPYING"))
            end

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "nghttp2_config",
                target = "nghttp2::config",
                version = ver,
                kind = "INTERFACE",
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = "nghttp2_config",
                file = "nghttp2_config",
                description = "nghttp2 L0 canonical pure-platform config and public headers",
                version = ver,
                libs = {},
            })
            return {
                includes = { incDir },
                libdirs = {},
                libs = {},
                cmake_package = "nghttp2_config",
                cmake_target = "nghttp2::config",
                pc_name = "nghttp2_config",
            }
        end,
    }
end

function M.atom(spec)
    assert(type(spec) == "table" and spec.atom_name and spec.lib_name, "nghttp2/_common: missing atom spec")
    return {
        resolve_inputs = resolve_source_inputs,
        build = function(ctx)
            local fs = ctx.fs
            local recipe = ctx.use("plugins/recipe")
            local atomic = recipe.atomic
            local tc = ctx.use("plugins/toolchain/c-toolchain")
            local prof = tc.target_profile(ctx.target_facts)
            local ver = tostring(ctx.version or "1.65.0")
            atomic.check_version_range(ctx.name, ver, "1.0.0", "6.99.99")

            local cfgDep = assert(ctx.dep("ports/nghttp2/config"), "missing ports/nghttp2/config")
            local srcDir = recipe.acquire_source(ctx)
            local sources = collect_atom_sources(fs, util.join(srcDir, "lib"), spec.atom_name)

            local privInc = util.join(cfgDep.prefix, "share", "nghttp2-internal")
            local pubInc = util.join(cfgDep.prefix, "include")
            fs.mkdirs(util.join(ctx.prefix, "include"))

            local findDeps, linkTargets, pcReqs = {}, {}, {}
            for _, dm in ipairs(ctx.deps() or {}) do
                if dm.exports_link_artifacts ~= false and dm.cmake_package and dm.cmake_target and dm.key then
                    findDeps[#findDeps + 1] = { package = dm.cmake_package, target = dm.cmake_target, key = dm.key }
                    linkTargets[#linkTargets + 1] = dm.cmake_target
                    if dm.pc_name then pcReqs[#pcReqs + 1] = dm.pc_name end
                end
            end

            local defs = { "HAVE_CONFIG_H", "BUILDING_NGHTTP2" }
            if prof.os == "windows" then defs[#defs + 1] = "NGHTTP2_STATICLIB" end
            atomic.build_atomic_lib(ctx, {
                lib_name = spec.lib_name,
                version = ver,
                shared = false,
                sources = sources,
                include_dirs = { privInc, pubInc, util.join(srcDir, "lib"), util.join(srcDir, "lib", "includes") },
                defines = defs,
                c_standard = "11",
            })

            local libNames = atomic.shared_lib_names(spec.lib_name, ver, "14", prof.os)
            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = spec.cmake_package,
                target = spec.cmake_target,
                version = ver,
                kind = "STATIC",
                location = "lib/" .. libNames.static,
                find_deps = findDeps,
                link_libraries = linkTargets,
                compile_definitions = { "NGHTTP2_STATICLIB" },
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = spec.pc_name,
                file = spec.pc_name,
                description = spec.description or ("nghttp2 atomic component: " .. spec.atom_name),
                version = ver,
                requires = util.uniq(pcReqs),
                libs = { "-l" .. spec.lib_name },
                cflags = { "-DNGHTTP2_STATICLIB" },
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

function M.libnghttp2()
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
            local ver = tostring(ctx.version or "1.65.0")
            local sover = "14"
            local isShared = (ctx.active_features and ctx.active_features.shared == true)

            local cfgDep = assert(ctx.dep("ports/nghttp2/config"), "missing ports/nghttp2/config")
            local atomOrder = {
                { id = "ports/nghttp2/session", lib = "nghttp2_session" },
                { id = "ports/nghttp2/frame",   lib = "nghttp2_frame" },
                { id = "ports/nghttp2/hpack",   lib = "nghttp2_hpack" },
            }
            local atomLibs = {}
            for _, a in ipairs(atomOrder) do
                local dm = assert(ctx.dep(a.id), "missing " .. a.id)
                local p = assert(atomic.find_dep_lib(dm, { a.lib }, { static_only = true }), "missing archive for " .. a.id)
                atomLibs[#atomLibs + 1] = p
            end

            -- Copy public headers from L0 config into libnghttp2 prefix so single -I works cleanly
            local dstPub = util.join(ctx.prefix, "include", "nghttp2")
            local srcPub = util.join(cfgDep.prefix, "include", "nghttp2")
            fs.mkdirs(dstPub)
            for _, rel in ipairs(fs.walk_files(srcPub) or {}) do
                if rel:match("%.h$") then
                    fs.copy(util.join(srcPub, rel), util.join(dstPub, rel))
                end
            end
            local docSrc = util.join(cfgDep.prefix, "share", "doc", "nghttp2", "COPYING")
            if fs.isfile(docSrc) then
                fs.mkdirs(util.join(ctx.prefix, "share", "doc", "nghttp2"))
                fs.copy(docSrc, util.join(ctx.prefix, "share", "doc", "nghttp2", "COPYING"))
            end

            atomic.assemble_library(ctx, {
                lib_name = "nghttp2",
                version = ver,
                soversion = sover,
                shared = isShared,
                atom_archives = atomLibs,
                dep_keys = {},
            })
            local names = atomic.shared_lib_names("nghttp2", ver, sover, prof.os)

            atomic.write_cmake_config({
                prefix = ctx.prefix,
                package = "nghttp2",
                target = "nghttp2::nghttp2",
                version = ver,
                kind = isShared and "SHARED" or "STATIC",
                location = "lib/" .. (isShared and names.real or names.static),
                soname = isShared and names.soname or nil,
                compile_definitions = isShared and {} or { "NGHTTP2_STATICLIB" },
                artifact_key = ctx.key,
            })
            atomic.write_pc({
                prefix = ctx.prefix,
                name = "libnghttp2",
                file = "libnghttp2",
                description = "HTTP/2 C library (thin-assembled from hpack + frame + session atoms)",
                version = ver,
                libs = { "-lnghttp2" },
                cflags = isShared and {} or { "-DNGHTTP2_STATICLIB" },
            })
            return {
                linkage = isShared and "shared" or "static",
                includes = { util.join(ctx.prefix, "include") },
                libdirs = { util.join(ctx.prefix, "lib") },
                libs = { "nghttp2" },
                defines = isShared and {} or { "NGHTTP2_STATICLIB" },
                binaries = {},
                cmake_package = "nghttp2",
                cmake_target = "nghttp2::nghttp2",
                pc_name = "libnghttp2",
            }
        end,
    }
end

return M
