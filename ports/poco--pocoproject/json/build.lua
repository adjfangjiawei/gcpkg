-- poco-json 1.14.1 -- atomic Poco C++ JSON component port (links poco-foundation).
-- Compatible upstream range: Poco 1.12.x .. 1.14.x (JSON/ + cmake/PocoMacros.cmake layout).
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
local ATOMIC_CMAKE = [[
cmake_minimum_required(VERSION 3.15)
project(Poco)
file(STRINGS "${PROJECT_SOURCE_DIR}/libversion" SHARED_LIBRARY_VERSION)
file(STRINGS "${PROJECT_SOURCE_DIR}/VERSION" PACKAGE_VERSION)
string(REGEX REPLACE "^([0-9]+\\.[0-9]+\\.[0-9]+).*" "\\1" PROJECT_VERSION "${PACKAGE_VERSION}")
list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
include(GNUInstallDirs)
include(PocoMacros)
option(BUILD_SHARED_LIBS "Build shared libraries" OFF)
option(ENABLE_TESTS "Build tests" OFF)
option(ENABLE_SAMPLES "Build samples" OFF)
include(DefinePlatformSpecific)
set(PocoConfigPackageLocation "${CMAKE_INSTALL_LIBDIR}/cmake/Poco")
find_package(PocoFoundation REQUIRED PATHS ${CMAKE_PREFIX_PATH} PATH_SUFFIXES lib/cmake/Poco lib64/cmake/Poco)
add_subdirectory(JSON)
]]

return recipe.cmake {
    cmake = { defines = {} },
    pre_build = function(ctx)
        -- Replace monolithic 592-line root CMakeLists.txt with lean atomic entry (<0.5s configure).
        fs.write(util.join(ctx.src, "CMakeLists.txt"), ATOMIC_CMAKE)
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "PocoJSON" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
