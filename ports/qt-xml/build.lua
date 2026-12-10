-- qt-xml 6.8.2 -- atomic Qt 6 Xml (DOM) module built standalone against qt-core.
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "qt-xml",
    version = "6.8.2",
    license = "LGPL-3.0/GPL-2.0/GPL-3.0",
    homepage = "https://www.qt.io/",
    description = "Atomic Qt 6 Xml (DOM) library decoupled from qtbase (links against qt-core)",
    source = {
        url = "https://codeload.github.com/qt/qtbase/tar.gz/refs/tags/v6.8.2",
        strip = 1,
        extract_paths = { "*/src/xml/*" },
    },
    dependencies = { "qt-core" },
    pre_build = function(ctx)
        local core = assert(ctx.dep("qt-core"), "gcpkg: qt-xml requires qt-core")
        local ver = ctx.version or "6.8.2"
        local major, minor, patch = ver:match("^(%d+)%.(%d+)%.(%d+)")
        major, minor, patch = major or "6", minor or "8", patch or "2"
        local privInc = util.join(core.prefix, "include", "QtCore", ver)
        local privInc2 = util.join(privInc, "QtCore")
        local mkspec = util.join(core.prefix, "mkspecs", "linux-clang")
        if not fs.isfile(util.join(mkspec, "qplatformdefs.h")) then
            mkspec = util.join(core.prefix, "mkspecs", "linux-g++")
        end
        local cmake = string.format([[
cmake_minimum_required(VERSION 3.16)
project(Qt6Xml VERSION %s.%s.%s LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
option(BUILD_SHARED_LIBS "Build shared library" OFF)
option(QT_FEATURE_dom "Enable DOM XML classes" ON)

set(GEN_INC "${CMAKE_CURRENT_BINARY_DIR}/include/QtXml")
file(MAKE_DIRECTORY "${GEN_INC}")
file(WRITE "${GEN_INC}/qtxml-config.h" "#define QT_FEATURE_dom 1\n")
file(WRITE "${GEN_INC}/qtxmlversion.h" "#define QTXML_VERSION_STR \"%s\"\n#define QTXML_VERSION 0x060802\n")
file(WRITE "${GEN_INC}/qtxmlexports.h" "#include <QtCore/qcompilerdetection.h>\n#include <QtCore/qtconfigmacros.h>\n#include <QtCore/qtdeprecationmarkers.h>\n#define Q_XML_EXPORT\n#define QT_XML_INLINE_SINCE(major, minor) 1\n#define QT_XML_REMOVED_SINCE(major, minor) 0\n")
file(WRITE "${GEN_INC}/QDomDocument" "#include \"qdom.h\"\n")
file(WRITE "${GEN_INC}/QDomElement" "#include \"qdom.h\"\n")
file(WRITE "${GEN_INC}/QDomNode" "#include \"qdom.h\"\n")
file(WRITE "${GEN_INC}/QtXml" "#include \"qtxmlglobal.h\"\n#include \"qdom.h\"\n")

file(GLOB_RECURSE XML_HDRS "src/xml/*.h")
file(COPY ${XML_HDRS} DESTINATION "${GEN_INC}")
set(XML_SOURCES)
if(QT_FEATURE_dom)
  list(APPEND XML_SOURCES src/xml/dom/qdom.cpp src/xml/dom/qdomhelpers.cpp)
endif()

add_library(Qt6Xml ${XML_SOURCES})
target_compile_definitions(Qt6Xml PRIVATE QT_BUILD_XML_LIB QT_NO_CAST_FROM_ASCII QT_NO_FOREACH)
target_include_directories(Qt6Xml PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_BINARY_DIR}/include>"
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_BINARY_DIR}/include/QtXml>"
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/src/xml>"
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/src/xml/dom>"
  "$<BUILD_INTERFACE:%s/include>"
  "$<BUILD_INTERFACE:%s/include/QtCore>"
  "$<BUILD_INTERFACE:%s>"
  "$<BUILD_INTERFACE:%s>"
  "$<BUILD_INTERFACE:%s>"
  "$<INSTALL_INTERFACE:include>"
  "$<INSTALL_INTERFACE:include/QtXml>"
)
install(TARGETS Qt6Xml ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES src/xml/qtxmlglobal.h src/xml/dom/qdom.h DESTINATION include/QtXml)
install(DIRECTORY "${GEN_INC}/" DESTINATION include/QtXml)
]], major, minor, patch, ver, core.prefix, core.prefix, privInc, privInc2, mkspec)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/QtXml" },
        libdirs = { "@LIBDIR@" },
        libs = { "Qt6Xml" },
        binaries = {},
    },
}
