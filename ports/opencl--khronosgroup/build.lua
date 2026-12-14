-- opencl 2026.05.29 -- gcpkg port definition.
-- Khronos OpenCL ICD loader on the source-built opencl-headers port.
-- License files are installed under share/doc/opencl by gcpkg.port_helpers.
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
        local helpers = ctx.use("plugins/recipe").helpers
        local fs = ctx.fs
        local _spec = (function()
return recipe.cmake {
    cmake = {
        generator = "Ninja",
        defines = function(ctx)
            local inc = helpers.dep_include(ctx, "opencl-headers")
            return {
                CMAKE_INSTALL_LIBDIR = "lib",
                CMAKE_PREFIX_PATH = helpers.cmake_prefix(ctx),
                CMAKE_C_FLAGS = "-I" .. inc,
                CMAKE_CXX_FLAGS = "-I" .. inc,
                OPENCL_ICD_LOADER_HEADERS_DIR = inc,
            }
        end,
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/CL" },
        libdirs = { "@LIBDIR@" },
        libs = { "OpenCL" },
        binaries = {},
        defines = { "CL_TARGET_OPENCL_VERSION=310" },
        link_flags = { "-ldl", "-lpthread" },
    },
    post_install = function(ctx)
        local inc = util.join(ctx.prefix, "include")
        fs.mkdirs(inc)
        local dep_inc = helpers.dep_include(ctx, "opencl-headers")
        local cl = util.join(dep_inc, "CL")
        if fs.isdir(cl) then
            ctx.exec({ "cp", "-a", cl, inc }, { log = ctx.log })
        end
        local extra = util.join(ctx.src, "include", "cl_khr_icd2.h")
        if fs.isfile(extra) and fs.isdir(util.join(inc, "CL")) then
            ctx.exec({ "cp", "-a", extra, util.join(inc, "CL") }, { log = ctx.log })
        end
        helpers.license(ctx, { "LICENSE" })
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
