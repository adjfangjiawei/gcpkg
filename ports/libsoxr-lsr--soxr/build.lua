-- libsoxr-lsr 0.1.3 -- atomic libsamplerate-compatible wrapper linking libsoxr.
-- Uses a lean self-contained atomic CMakeLists.txt (compatible with soxr 0.1.x).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local atomic = require("gcpkg.atomic")

return recipe.cmake {
    name = "libsoxr-lsr--soxr",
    version = "0.1.3",
    license = "LGPL-2.1",
    homepage = "https://sourceforge.net/projects/soxr/",
    description = "SoX Resampler libsamplerate-compatible wrapper library (libsoxr-lsr)",
    source = {
        url = "https://downloads.sourceforge.net/project/soxr/soxr-0.1.3-Source.tar.xz",
        strip = 1,
    },
    dependencies = { "libsoxr--soxr" },
    pre_build = function(ctx)
        local vinfo = atomic.detect_version(ctx.src, ctx.version)
        atomic.check_version_range("libsoxr-lsr", vinfo.version, "0.1.0", "0.2.0")
        local dep = assert(atomic.find_dep(ctx, "libsoxr--soxr"), "libsoxr-lsr requires libsoxr")
        local soxrInc = util.join(dep.prefix, "include")
        local soxrLibDir = fs.isdir(util.join(dep.prefix, "lib"))
            and util.join(dep.prefix, "lib") or util.join(dep.prefix, "lib64")
        local soxrLib = nil
        for _, cand in ipairs({ "libsoxr.so", "libsoxr.a", "libsoxr.dylib" }) do
            local p = util.join(soxrLibDir, cand)
            if fs.isfile(p) then soxrLib = p; break end
        end
        assert(soxrLib, "libsoxr-lsr: libsoxr library not found in " .. soxrLibDir)

        local cml = string.format([[
cmake_minimum_required(VERSION 3.16)
project(soxr-lsr VERSION %s LANGUAGES C)

include(GNUInstallDirs)
include(CMakePackageConfigHelpers)

set(HAVE_STDBOOL_H 1)
set(HAVE_STDINT_H 1)
set(HAVE_FENV_H 1)
set(HAVE_LRINT 1)
configure_file(soxr-config.h.in "${CMAKE_CURRENT_BINARY_DIR}/soxr-config.h")

add_library(soxr-lsr src/soxr-lsr.c)
set_target_properties(soxr-lsr PROPERTIES
    VERSION 0.1.9
    SOVERSION 0
    C_STANDARD 99
    INSTALL_RPATH "%s"
)
target_include_directories(soxr-lsr
    PRIVATE
        "${CMAKE_CURRENT_BINARY_DIR}"
        "${CMAKE_CURRENT_SOURCE_DIR}/src"
        "%s"
    INTERFACE
        $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/src>
        $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
)
target_link_libraries(soxr-lsr PUBLIC "%s" m)

install(TARGETS soxr-lsr
    EXPORT SoxrLsrTargets
    ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)
install(FILES src/soxr-lsr.h DESTINATION ${CMAKE_INSTALL_INCLUDEDIR})
install(EXPORT SoxrLsrTargets
    FILE SoxrLsrTargets.cmake
    NAMESPACE Soxr::
    DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/SoxrLsr
)
file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/SoxrLsrConfig.cmake"
    "include(\"${CMAKE_CURRENT_LIST_DIR}/SoxrLsrTargets.cmake\")\n")
write_basic_package_version_file(
    "${CMAKE_CURRENT_BINARY_DIR}/SoxrLsrConfigVersion.cmake"
    VERSION ${PROJECT_VERSION}
    COMPATIBILITY SameMajorVersion
)
install(FILES
    "${CMAKE_CURRENT_BINARY_DIR}/SoxrLsrConfig.cmake"
    "${CMAKE_CURRENT_BINARY_DIR}/SoxrLsrConfigVersion.cmake"
    DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/SoxrLsr
)
]], vinfo.version, soxrLibDir, soxrInc, soxrLib)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cml)
    end,
    post_install = function(ctx)
        atomic.write_pkgconfig {
            prefix = ctx.prefix,
            name = "soxr-lsr",
            version = ctx.version,
            description = "SoX Resampler libsamplerate-compatible wrapper",
            libs = { "soxr-lsr" },
            requires = { "soxr" },
        }
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "soxr-lsr" },
        binaries = {},
    },
}
