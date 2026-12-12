-- libzopfli 1.0.3 -- atomic pure-C Zopfli DEFLATE/gzip/zlib compression library.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    pre_build = function(ctx)
        local cm = [[
cmake_minimum_required(VERSION 3.10)
project(libzopfli VERSION 1.0.3 LANGUAGES C)
include(GNUInstallDirs)

file(GLOB ZOPFLI_SRCS CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/src/zopfli/*.c")
list(FILTER ZOPFLI_SRCS EXCLUDE REGEX "zopfli_bin\\.c$")

add_library(zopfli ${ZOPFLI_SRCS})
target_include_directories(zopfli PUBLIC
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/src/zopfli>
    $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
)
set_target_properties(zopfli PROPERTIES
    VERSION ${PROJECT_VERSION}
    SOVERSION ${PROJECT_VERSION_MAJOR}
)
if(UNIX AND NOT (BEOS OR HAIKU))
    target_link_libraries(zopfli PRIVATE m)
endif()

install(TARGETS zopfli
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
    ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)
install(FILES src/zopfli/zopfli.h DESTINATION ${CMAKE_INSTALL_INCLUDEDIR})
]]
        gcpkg.fs.write(ctx.src .. "/CMakeLists.txt", cm)
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "zopfli" },
        link_flags = { "-lm" },
        binaries = {},
    },
}
