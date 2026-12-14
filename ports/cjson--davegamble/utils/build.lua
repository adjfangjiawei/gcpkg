-- cjson-utils 1.7.18 -- atomic cJSON_Utils library (JSON Pointer, Patch, Merge Patch; links cjson-core).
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
        local core = assert(ctx.dep("cjson--davegamble/core"), "missing cjson-core")
        local cmake = string.format([[
cmake_minimum_required(VERSION 3.16)
project(cjson_utils LANGUAGES C)
option(BUILD_SHARED_LIBS "Build shared libcjson_utils" OFF)
add_library(cjson_utils cJSON_Utils.c)
target_include_directories(cjson_utils PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}>"
  "$<BUILD_INTERFACE:%s/include>"
  "$<BUILD_INTERFACE:%s/include/cjson>"
  "$<INSTALL_INTERFACE:include>"
  "$<INSTALL_INTERFACE:include/cjson>"
)
install(TARGETS cjson_utils ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES cJSON_Utils.h DESTINATION include/cjson)
]], core.prefix, core.prefix)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/cjson" },
        libdirs = { "@LIBDIR@" },
        libs = { "cjson_utils" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
