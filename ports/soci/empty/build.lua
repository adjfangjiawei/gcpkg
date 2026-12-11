-- soci-empty 4.0.3 -- atomic SOCI empty backend linking soci-core.
-- Uses a lean self-contained atomic CMakeLists.txt (compatible with SOCI 4.x).
local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local atomic = require("gcpkg.atomic")

return recipe.cmake {
    name = "soci/empty",
    version = "4.0.3",
    license = "BSL-1.0",
    homepage = "https://soci.sourceforge.net",
    description = "SOCI empty reference database backend (libsoci_empty)",
    source = {
        url = "https://codeload.github.com/SOCI/soci/tar.gz/refs/tags/v4.0.3",
        strip = 1,
    },
    dependencies = { "soci/core" },
    pre_build = function(ctx)
        local vinfo = atomic.detect_version(ctx.src, ctx.version)
        atomic.check_version_range("soci-empty", vinfo.version, "4.0.0", "5.0.0")
        local core = assert(atomic.find_dep(ctx, "soci/core"), "soci-empty requires soci-core")
        local coreInc = util.join(core.prefix, "include")
        local coreLibDir = fs.isdir(util.join(core.prefix, "lib"))
            and util.join(core.prefix, "lib") or util.join(core.prefix, "lib64")
        local coreLib = nil
        for _, cand in ipairs({ "libsoci_core.so", "libsoci_core.a", "libsoci_core.dylib" }) do
            local p = util.join(coreLibDir, cand)
            if fs.isfile(p) then coreLib = p; break end
        end
        assert(coreLib, "soci-empty: libsoci_core not found in " .. coreLibDir)

        local srcDir = util.join(ctx.src, "src", "backends", "empty")
        local srcs = atomic.collect_files(srcDir, { "%.cpp$" })
        assert(#srcs > 0, "soci-empty: no backend sources found")
        local srcLines = {}
        for _, f in ipairs(srcs) do
            srcLines[#srcLines + 1] = '    "' .. f .. '"'
        end

        local cml = string.format([[
cmake_minimum_required(VERSION 3.16)
project(soci-empty VERSION %s LANGUAGES CXX)

include(GNUInstallDirs)
include(CMakePackageConfigHelpers)

add_library(soci_empty
%s
)
set_target_properties(soci_empty PROPERTIES
    VERSION ${PROJECT_VERSION}
    SOVERSION ${PROJECT_VERSION_MAJOR}.${PROJECT_VERSION_MINOR}
    CXX_STANDARD 11
    CXX_STANDARD_REQUIRED ON
    INSTALL_RPATH "%s"
)
target_include_directories(soci_empty
    PRIVATE
        "%s"
        "${CMAKE_CURRENT_SOURCE_DIR}/include"
        "${CMAKE_CURRENT_SOURCE_DIR}/include/private"
    INTERFACE
        $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
)
target_link_libraries(soci_empty PUBLIC "%s")

install(TARGETS soci_empty
    EXPORT SociEmptyTargets
    ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)
install(FILES include/soci/empty/soci-empty.h
    DESTINATION ${CMAKE_INSTALL_INCLUDEDIR}/soci/empty
)
install(EXPORT SociEmptyTargets
    FILE SociEmptyTargets.cmake
    NAMESPACE SOCI::
    DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/SociEmpty
)
file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/SociEmptyConfig.cmake"
    "include(\"${CMAKE_CURRENT_LIST_DIR}/SociEmptyTargets.cmake\")\n")
write_basic_package_version_file(
    "${CMAKE_CURRENT_BINARY_DIR}/SociEmptyConfigVersion.cmake"
    VERSION ${PROJECT_VERSION}
    COMPATIBILITY SameMajorVersion
)
install(FILES
    "${CMAKE_CURRENT_BINARY_DIR}/SociEmptyConfig.cmake"
    "${CMAKE_CURRENT_BINARY_DIR}/SociEmptyConfigVersion.cmake"
    DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/SociEmpty
)
]], vinfo.version, table.concat(srcLines, "\n"), coreLibDir, coreInc, coreLib)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cml)
    end,
    post_install = function(ctx)
        atomic.write_pkgconfig {
            prefix = ctx.prefix,
            name = "soci-empty",
            version = ctx.version,
            description = "SOCI empty reference backend",
            libs = { "soci_empty" },
        }
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "soci_empty" },
        binaries = {},
    },
}
