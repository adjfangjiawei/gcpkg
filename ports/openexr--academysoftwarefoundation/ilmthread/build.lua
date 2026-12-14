-- openexr-ilmthread 3.3.2 -- atomic OpenEXR IlmThread task/threadpool library.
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
        local iex = assert(ctx.dep("openexr--academysoftwarefoundation/iex"), "gcpkg: openexr-ilmthread requires openexr-iex")
        local ver = ctx.version or "3.3.2"
        local maj, min, pat = ver:match("^(%d+)%.(%d+)%.(%d+)")
        maj, min, pat = maj or "3", min or "3", pat or "2"
        local cmake = string.format([[
cmake_minimum_required(VERSION 3.16)
project(IlmThread VERSION %s.%s.%s LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
option(ILMTHREAD_ENABLE_THREADING "Enable POSIX/std threading" ON)
file(MAKE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR")
file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR/IlmThreadConfig.h"
"#pragma once\n#define ILMTHREAD_THREADING_ENABLED 1\n#define ILMTHREAD_HAVE_POSIX_SEMAPHORES 1\n#define ILMTHREAD_INTERNAL_NAMESPACE IlmThread_%s_%s\n#define ILMTHREAD_NAMESPACE IlmThread\n#define ILMTHREAD_INTERNAL_NAMESPACE_HEADER_ENTER namespace ILMTHREAD_INTERNAL_NAMESPACE {\n#define ILMTHREAD_INTERNAL_NAMESPACE_HEADER_EXIT }\n#define ILMTHREAD_INTERNAL_NAMESPACE_SOURCE_ENTER namespace ILMTHREAD_INTERNAL_NAMESPACE {\n#define ILMTHREAD_INTERNAL_NAMESPACE_SOURCE_EXIT }\n")
file(GLOB ILM_SRCS "src/lib/IlmThread/*.cpp")
list(FILTER ILM_SRCS EXCLUDE REGEX "Win32\.cpp$")
file(GLOB ILM_HDRS "src/lib/IlmThread/*.h")
add_library(IlmThread ${ILM_SRCS})
target_compile_definitions(IlmThread PRIVATE ILMTHREAD_EXPORTS)
target_include_directories(IlmThread PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR>"
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/src/lib/IlmThread>"
  "$<BUILD_INTERFACE:%s/include>"
  "$<BUILD_INTERFACE:%s/include/OpenEXR>"
  "$<INSTALL_INTERFACE:include>"
  "$<INSTALL_INTERFACE:include/OpenEXR>")
target_link_libraries(IlmThread PUBLIC pthread)
install(TARGETS IlmThread ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES ${ILM_HDRS} "${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR/IlmThreadConfig.h" DESTINATION include/OpenEXR)
]], maj, min, pat, maj, min, iex.prefix, iex.prefix)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/OpenEXR" },
        libdirs = { "@LIBDIR@" },
        libs = { "IlmThread" },
        link_flags = { "-lpthread" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
