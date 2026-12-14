-- catch2-main 3.7.1 -- atomic Catch2 default main() driver library (links catch2-core).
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
        local core = assert(ctx.dep("catch2--catchorg/core"), "missing catch2-core")
        local cmake = string.format([[
cmake_minimum_required(VERSION 3.16)
project(Catch2Main LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
option(BUILD_SHARED_LIBS "Build shared libCatch2Main" OFF)
add_library(Catch2Main src/catch2/internal/catch_main.cpp)
target_include_directories(Catch2Main PRIVATE "%s/include" "${CMAKE_CURRENT_SOURCE_DIR}/src")
install(TARGETS Catch2Main ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
]], core.prefix)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = {},
        libdirs = { "@LIBDIR@" },
        libs = { "Catch2Main" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
