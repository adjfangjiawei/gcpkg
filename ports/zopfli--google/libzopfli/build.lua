-- libzopfli 1.0.3 -- atomic pure-C Zopfli DEFLATE/gzip/zlib compression library.
local recipe = require("gcpkg.recipe")

return recipe.cmake {
    name = "zopfli--google/libzopfli",
    version = "1.0.3",
    license = "Apache-2.0",
    homepage = "https://github.com/google/zopfli",
    description = "Atomic pure-C Zopfli DEFLATE/gzip/zlib compression library",
    source = {
        url = "https://codeload.github.com/google/zopfli/tar.gz/refs/tags/zopfli-1.0.3",
        sha256 = "e955a7739f71af37ef3349c4fa141c648e8775bceb2195be07e86f8e638814bd",
        strip = 1,
    },
    dependencies = {},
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
