-- ports/vulkan--khronosgroup -- Atomic direct-C build of Khronos Vulkan ICD Loader (`libvulkan.so.1`)
-- via `plugins/systems/cc` (ZERO official CMake configure, strictly consumes Store `ports/vulkan--khronosgroup/headers`).
local util = require("gcpkg.util")

local CORE_LOADER_SRCS = {
    "allocation.c",
    "cJSON.c",
    "debug_utils.c",
    "extension_manual.c",
    "loader_environment.c",
    "gpa_helper.c",
    "loader.c",
    "loader_json.c",
    "log.c",
    "murmurhash.c",
    "settings.c",
    "stack_allocation.c",
    "terminator.c",
    "trampoline.c",
    "unknown_function_handling.c",
    "wsi.c",
}

return {
    build = function(ctx)
        local fs = ctx.fs
        local acq = ctx.use("plugins/acquire/source-acquire")
        local cc = ctx.use("plugins/systems/cc")
        local pc = ctx.has("plugins/toolchain/pkgconfig") and ctx.use("plugins/toolchain/pkgconfig") or nil
        local hdrDep = ctx.dep("ports/vulkan--khronosgroup/headers")
        local srcDir = acq.prepare(ctx.mode_def.source, ctx.src_dir, {
            scope = { has = function(_, c) return ctx.has(c) end, use = function(_, c) return ctx.use(c) end },
            cache_dir = ctx.cache_dir,
            port_dir = ctx.port_dir,
            log = ctx.log,
        })

        local loaderDir = util.join(srcDir, "loader")
        local libDir = util.join(ctx.prefix, "lib")
        fs.mkdirs(libDir)

        local sources = {}
        for _, fn in ipairs(CORE_LOADER_SRCS) do
            local p = util.join(loaderDir, fn)
            if fs.isfile(p) then sources[#sources + 1] = p end
        end
        if ctx.os == "windows" then
            for _, fn in ipairs({ "loader_windows.c", "dirent_on_windows.c" }) do
                local p = util.join(loaderDir, fn)
                if fs.isfile(p) then sources[#sources + 1] = p end
            end
        else
            local p = util.join(loaderDir, "loader_linux.c")
            if fs.isfile(p) then sources[#sources + 1] = p end
        end

        local incs = {
            loaderDir,
            util.join(loaderDir, "generated"),
        }
        if hdrDep then
            for _, d in ipairs(hdrDep.includes or {}) do incs[#incs + 1] = d end
        end

        local defs = {
            "LOADER_ENABLE_LINUX_SORT=1",
            "FALLBACK_CONFIG_DIRS=\"/etc/xdg\"",
            "FALLBACK_DATA_DIRS=\"/usr/local/share:/usr/share\"",
            "SYSCONFDIR=\"/etc\"",
            "VK_LOADER_LAYERS_ENABLE_ALL=1",
        }
        if ctx.os ~= "windows" then
            defs[#defs + 1] = "_GNU_SOURCE"
            defs[#defs + 1] = "HAVE_ALLOCA_H=1"
            defs[#defs + 1] = "HAVE_SECURE_GETENV=1"
        end

        local isShared = not (ctx.features and ctx.features.static == true)
        cc.build_library(ctx, {
            name = "vulkan",
            sources = sources,
            includes = incs,
            defines = defs,
            libs = (ctx.os ~= "windows") and { "dl", "pthread", "m" } or { "cfgmgr32", "shlwapi" },
            shared = isShared,
            output_dir = libDir,
            version = ctx.version,
            soversion = "1",
        })

        if pc then
            pc.write_pc({
                prefix = ctx.prefix,
                name = "vulkan",
                version = ctx.version,
                description = "Khronos Vulkan ICD Loader",
                libs = { "vulkan" },
                libs_private = (ctx.os ~= "windows") and { "-ldl", "-lpthread", "-lm" } or {},
            })
        end

        return {
            scope = "store",
            portable = true,
            linkage = isShared and "shared" or "static",
            includes = hdrDep and hdrDep.includes or {},
            libdirs = { libDir },
            libs = { "vulkan" },
            binaries = {},
        }
    end,
}
