-- qt-concurrent 6.8.2 -- atomic Qt 6 Concurrent module built standalone against qt-core.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "qt/concurrent",
    version = "6.8.2",
    license = "LGPL-3.0/GPL-2.0/GPL-3.0",
    homepage = "https://www.qt.io/",
    description = "Atomic Qt 6 Concurrent high-level multithreading library (QtConcurrent::run/map/filter) decoupled from qtbase",
    source = {
        url = "https://codeload.github.com/qt/qtbase/tar.gz/refs/tags/v6.8.2",
        strip = 1,
        extract_paths = { "*/src/concurrent/*" },
    },
    dependencies = { "qt/core" },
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
