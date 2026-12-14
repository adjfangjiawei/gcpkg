-- dcgm--nvidia 4.7.0 -- NVIDIA DCGM client SDK stub library (dcgm_stub) + public C headers.
-- Builds NVIDIA's official static DCGM client stub (`libdcgm.a`) from DCGM 4.7.0 source,
-- dynamically binding the host NVIDIA DCGM driver runtime (`libdcgm.so.4`) via dlopen().
local util = require("gcpkg.util")

return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode and ctx.mode ~= "source" and ctx.mode ~= "builtin" then
            if ctx.mode_def and ctx.mode_def.channel and ctx.mode_def.channel.provider then
                local _ch = ctx.use(ctx.mode_def.channel.provider)
                return (_ch.install or _ch.install_pkg)(ctx, ctx.mode_def.channel, { version_range = ctx.doc and ctx.doc.version_range })
            elseif ctx.mode == "external" then
                return ctx.use("plugins/channels/external").bind_external(ctx, (ctx.mode_def and ctx.mode_def.probe) or {})
            end
        end
        local recipe = ctx.use("plugins/recipe")
        local fs = ctx.fs
        local _spec = (function()
return recipe.cmake {
    pre_build = function(ctx)
        local nv = assert(ctx.dep("nvidia"), "nvidia SDK dep missing")
        local nv_inc = (nv.includes and nv.includes[1]) or (nv.prefix .. "/include")
        local cm = table.concat({
            "cmake_minimum_required(VERSION 3.16)",
            "project(dcgm VERSION 4.7.0 LANGUAGES C)",
            "set(CMAKE_POSITION_INDEPENDENT_CODE ON)",
            "configure_file(dcgm_stub/version_config.h.in \"${CMAKE_CURRENT_BINARY_DIR}/version_config.h\" @ONLY)",
            "add_library(dcgm STATIC dcgm_stub/dcgm_stub_static.c dcgm_stub/GetNthMapsToken.c)",
            "target_compile_definitions(dcgm PRIVATE DCGM_API_EXPORT=1)",
            "target_include_directories(dcgm PRIVATE \"${CMAKE_CURRENT_BINARY_DIR}\" dcgmlib dcgmlib/src nvml-injection/include sdk/nvidia/nvml \"" .. nv_inc .. "\")",
            "install(TARGETS dcgm ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)",
            "install(FILES dcgmlib/dcgm_agent.h dcgmlib/dcgm_structs.h dcgmlib/dcgm_fields.h dcgmlib/dcgm_errors.h dcgmlib/dcgm_helpers.h dcgmlib/dcgm_api_export.h DESTINATION include)",
            "",
        }, "\n")
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cm)
    end,
    cmake = { defines = {}, args = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "dcgm" },
        link_flags = { "-ldl", "-lrt" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
