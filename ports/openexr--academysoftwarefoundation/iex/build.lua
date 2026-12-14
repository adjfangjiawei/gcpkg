-- openexr-iex 3.3.2 -- atomic OpenEXR Iex exception handling library (zero deps).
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
        local ver = ctx.version or "3.3.2"
        local maj, min, pat = ver:match("^(%d+)%.(%d+)%.(%d+)")
        maj, min, pat = maj or "3", min or "3", pat or "2"
        local cmake = string.format([[
cmake_minimum_required(VERSION 3.16)
project(Iex VERSION %s.%s.%s LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
file(MAKE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR")
file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR/OpenEXRConfig.h"
"#pragma once\n#define OPENEXR_VERSION_MAJOR %s\n#define OPENEXR_VERSION_MINOR %s\n#define OPENEXR_VERSION_PATCH %s\n#define OPENEXR_EXPORT\n#define OPENEXR_EXPORT_TYPE\n#define OPENEXR_EXPORT_ENUM\n#define OPENEXR_HIDDEN\n#define OPENEXR_EXPORT_TEMPLATE_TYPE\n#define OPENEXR_EXPORT_EXTERN_TEMPLATE\n")
file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR/IexConfig.h"
"#pragma once\n#define IEX_INTERNAL_NAMESPACE Iex_%s_%s\n#define IEX_NAMESPACE Iex\n#define IEX_INTERNAL_NAMESPACE_HEADER_ENTER namespace IEX_INTERNAL_NAMESPACE {\n#define IEX_INTERNAL_NAMESPACE_HEADER_EXIT }\n#define IEX_INTERNAL_NAMESPACE_SOURCE_ENTER namespace IEX_INTERNAL_NAMESPACE {\n#define IEX_INTERNAL_NAMESPACE_SOURCE_EXIT }\n")
file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR/IexConfigInternal.h" "#pragma once\n#define HAVE_UCONTEXT_H 1\n")
file(GLOB IEX_SRCS "src/lib/Iex/*.cpp")
file(GLOB IEX_HDRS "src/lib/Iex/*.h")
add_library(Iex ${IEX_SRCS})
target_compile_definitions(Iex PRIVATE IEX_EXPORTS)
target_include_directories(Iex PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR>"
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/src/lib/Iex>"
  "$<INSTALL_INTERFACE:include>"
  "$<INSTALL_INTERFACE:include/OpenEXR>")
install(TARGETS Iex ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES ${IEX_HDRS} "${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR/IexConfig.h" "${CMAKE_CURRENT_BINARY_DIR}/include/OpenEXR/OpenEXRConfig.h" DESTINATION include/OpenEXR)
]], maj, min, pat, maj, min, pat, maj, min)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/OpenEXR" },
        libdirs = { "@LIBDIR@" },
        libs = { "Iex" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
