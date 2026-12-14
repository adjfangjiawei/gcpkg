-- qt-concurrent 6.8.2 -- atomic Qt 6 Concurrent module built standalone against qt-core.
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
        local core = assert(ctx.dep("qt-core"), "gcpkg: qt-concurrent requires qt-core")
        local ver = ctx.version or "6.8.2"
        local major, minor, patch = ver:match("^(%d+)%.(%d+)%.(%d+)")
        major, minor, patch = major or "6", minor or "8", patch or "2"
        local privInc = util.join(core.prefix, "include", "QtCore", ver)
        local privInc2 = util.join(privInc, "QtCore")
        local cmake = string.format([[
cmake_minimum_required(VERSION 3.16)
project(Qt6Concurrent VERSION %s.%s.%s LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
option(BUILD_SHARED_LIBS "Build shared library" OFF)

set(GEN_INC "${CMAKE_CURRENT_BINARY_DIR}/include/QtConcurrent")
file(MAKE_DIRECTORY "${GEN_INC}")
file(WRITE "${GEN_INC}/qtconcurrentversion.h" "#define QTCONCURRENT_VERSION_STR \"%s\"\n#define QTCONCURRENT_VERSION 0x060802\n")
file(WRITE "${GEN_INC}/qtconcurrentexports.h" "#include <QtCore/qcompilerdetection.h>\n#include <QtCore/qtconfigmacros.h>\n#include <QtCore/qtdeprecationmarkers.h>\n#define Q_CONCURRENT_EXPORT\n")
file(WRITE "${GEN_INC}/QtConcurrent" "#include \"qtconcurrentrun.h\"\n#include \"qtconcurrentmap.h\"\n#include \"qtconcurrentfilter.h\"\n")

file(GLOB CONCURRENT_SOURCES "src/concurrent/*.cpp")
file(GLOB CONCURRENT_HEADERS "src/concurrent/*.h")
file(COPY ${CONCURRENT_HEADERS} DESTINATION "${GEN_INC}")

add_library(Qt6Concurrent ${CONCURRENT_SOURCES})
target_compile_definitions(Qt6Concurrent PRIVATE QT_BUILD_CONCURRENT_LIB QT_NO_FOREACH)
target_include_directories(Qt6Concurrent PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_BINARY_DIR}/include>"
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_BINARY_DIR}/include/QtConcurrent>"
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/src/concurrent>"
  "$<BUILD_INTERFACE:%s/include>"
  "$<BUILD_INTERFACE:%s/include/QtCore>"
  "$<BUILD_INTERFACE:%s>"
  "$<BUILD_INTERFACE:%s>"
  "$<INSTALL_INTERFACE:include>"
  "$<INSTALL_INTERFACE:include/QtConcurrent>"
)
install(TARGETS Qt6Concurrent ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES ${CONCURRENT_HEADERS} DESTINATION include/QtConcurrent)
install(DIRECTORY "${GEN_INC}/" DESTINATION include/QtConcurrent)
]], major, minor, patch, ver, core.prefix, core.prefix, privInc, privInc2)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/QtConcurrent" },
        libdirs = { "@LIBDIR@" },
        libs = { "Qt6Concurrent" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
