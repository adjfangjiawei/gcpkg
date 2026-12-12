-- libzopflipng 1.0.3 -- atomic ZopfliPNG optimization library (links store libzopfli).
local recipe = require("gcpkg.recipe")
local atomic = require("gcpkg.atomic")

return recipe.cmake {
    pre_build = function(ctx)
        local dep = atomic.find_dep(ctx, "zopfli--google/libzopfli")
        local zopfli_lib = dep.prefix .. "/lib"
        local cm = string.format([[
cmake_minimum_required(VERSION 3.10)
project(libzopflipng VERSION 1.0.3 LANGUAGES CXX)
include(GNUInstallDirs)

find_library(ZOPFLI_LIB NAMES zopfli PATHS "%s" NO_DEFAULT_PATH REQUIRED)

add_library(zopflipng
    src/zopflipng/zopflipng_lib.cc
    src/zopflipng/lodepng/lodepng.cpp
    src/zopflipng/lodepng/lodepng_util.cpp
)
target_include_directories(zopflipng PUBLIC
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/src/zopflipng>
    $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
)
target_link_libraries(zopflipng PUBLIC "${ZOPFLI_LIB}")
if(UNIX AND NOT (BEOS OR HAIKU))
    target_link_libraries(zopflipng PUBLIC m)
endif()
set_target_properties(zopflipng PROPERTIES
    VERSION ${PROJECT_VERSION}
    SOVERSION ${PROJECT_VERSION_MAJOR}
)

install(TARGETS zopflipng
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
    ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)
install(FILES src/zopflipng/zopflipng_lib.h DESTINATION ${CMAKE_INSTALL_INCLUDEDIR})
]], zopfli_lib)
        gcpkg.fs.write(ctx.src .. "/CMakeLists.txt", cm)
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "zopflipng" },
        link_flags = { "-lm" },
        binaries = {},
    },
}
