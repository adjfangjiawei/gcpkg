-- libsoxr-lsr 0.1.3 -- atomic libsamplerate-compatible wrapper linking libsoxr.
-- Uses a lean self-contained atomic CMakeLists.txt (compatible with soxr 0.1.x).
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
        local atomic = ctx.use("plugins/recipe").atomic
        local _spec = (function()
return recipe.cmake {
    pre_build = function(ctx)
        local vinfo = atomic.detect_version(ctx.src, ctx.version)
        atomic.check_version_range("libsoxr-lsr", vinfo.version, "0.1.0", "0.2.0")
        local dep = assert(atomic.find_dep(ctx, "soxr/lib"), "libsoxr-lsr requires libsoxr")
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
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
