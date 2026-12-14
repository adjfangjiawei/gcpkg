-- poco-foundation 1.14.1 -- atomic Poco C++ Foundation component port.
-- Compatible upstream range: Poco 1.12.x .. 1.14.x (Foundation/ + cmake/PocoMacros.cmake layout).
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
option(POCO_UNBUNDLED "Use external atomic ports for pcre2, zlib, utf8proc" ON)
option(POCO_ENABLE_STD_MUTEX "Use std::mutex" OFF)
option(POCO_NO_FORK_EXEC "Disable fork/exec" OFF)
option(ENABLE_TESTS "Build tests" OFF)
option(ENABLE_SAMPLES "Build samples" OFF)
if(POCO_ENABLE_STD_MUTEX)
    add_compile_definitions(POCO_ENABLE_STD_MUTEX)
endif()
if(POCO_NO_FORK_EXEC)
    add_compile_definitions(POCO_NO_FORK_EXEC=1)
endif()
include(DefinePlatformSpecific)
set(PocoConfigPackageLocation "${CMAKE_INSTALL_LIBDIR}/cmake/Poco")
add_subdirectory(Foundation)
if(POCO_UNBUNDLED)
    install(FILES cmake/FindPCRE2.cmake cmake/FindUtf8Proc.cmake DESTINATION "${PocoConfigPackageLocation}")
endif()
]]

return recipe.cmake {
    cmake = { defines = {} },
    pre_build = function(ctx)
        -- Replace monolithic 592-line root CMakeLists.txt with lean atomic entry (no OpenSSL/DB/Apache probes).
        fs.write(util.join(ctx.src, "CMakeLists.txt"), ATOMIC_CMAKE)
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "PocoFoundation" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
