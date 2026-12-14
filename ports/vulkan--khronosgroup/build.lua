-- Thin Assembly Umbrella for `ports/vulkan--khronosgroup` (`libvulkan.so.1`)
-- Merges 10 pre-built functional C atoms + Store `ports/cjson--davegamble/core` with ZERO C recompilation!
local util = require("gcpkg.util")
local common = load_local("_common.lua")

local ATOMS = {
    { id = "ports/vulkan--khronosgroup/allocation",  lib = "vulkan_allocation" },
    { id = "ports/vulkan--khronosgroup/log",         lib = "vulkan_log" },
    { id = "ports/vulkan--khronosgroup/gpa",         lib = "vulkan_gpa" },
    { id = "ports/vulkan--khronosgroup/json",        lib = "vulkan_json" },
    { id = "ports/vulkan--khronosgroup/wsi",         lib = "vulkan_wsi" },
    { id = "ports/vulkan--khronosgroup/debug-utils", lib = "vulkan_debug_utils" },
    { id = "ports/vulkan--khronosgroup/trampoline",  lib = "vulkan_trampoline" },
    { id = "ports/vulkan--khronosgroup/extensions",  lib = "vulkan_extensions" },
    { id = "ports/vulkan--khronosgroup/platform",    lib = "vulkan_platform" },
    { id = "ports/vulkan--khronosgroup/core",        lib = "vulkan_core" },
}

return {
    build = function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local atomic = recipe.atomic
        local prof = tc.target_profile(ctx.target_facts)
        local isShared = not (ctx.active_features and ctx.active_features.static == true)

        local hdrDep = assert(ctx.dep("ports/vulkan--khronosgroup/headers"), "missing ports/vulkan--khronosgroup/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")
        local cjDep = assert(ctx.dep("ports/cjson--davegamble/core"), "missing ports/cjson--davegamble/core")
        local cjLib = atomic.find_dep_lib(cjDep, { "cjson", "cjson_core" })

        local archives = {}
        for _, sp in ipairs(ATOMS) do
            local d = assert(ctx.dep(sp.id), "missing atomic dependency " .. sp.id)
            archives[#archives + 1] = assert(atomic.find_dep_lib(d, { sp.lib }, { static_only = true }),
                "missing static archive for " .. sp.id)
        end

        local linkLibs = {}
        if cjLib then linkLibs[#linkLibs + 1] = cjLib end
        if prof.os ~= "windows" then
            linkLibs[#linkLibs + 1] = "dl"
            linkLibs[#linkLibs + 1] = "pthread"
            linkLibs[#linkLibs + 1] = "m"
        else
            linkLibs[#linkLibs + 1] = "cfgmgr32"
            linkLibs[#linkLibs + 1] = "shlwapi"
        end

        local verInfo = atomic.parse_semver(ctx.version) or { version = ctx.version, major = 1 }
        atomic.assemble_library(ctx, {
            lib_name = "vulkan",
            atom_archives = archives,
            shared = isShared,
            version = verInfo.version,
            soversion = "1",
            languages = "C",
            link_libraries = linkLibs,
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return common.export_lib_metadata(ctx, atomic, prof, {
            lib_name = "vulkan",
            cmake_package = "VulkanLoader",
            cmake_target = "Vulkan::Vulkan",
            pc_name = "vulkan",
            pc_description = "Khronos Vulkan ICD Loader (thin-assembled from 10 functional atoms + Store cJSON)",
            version = verInfo.version,
            soversion = "1",
            shared = isShared,
            hdr_inc = hdrInc,
        })
    end,
}
