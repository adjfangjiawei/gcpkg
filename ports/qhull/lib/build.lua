-- libqhull 2020.2 -- atomic Qhull C computational geometry library (lean atomic CMakeLists.txt with full CMake/pkg-config parity).
-- Compatible upstream range: Qhull 2020.x / v8.x (src/libqhull + src/libqhull_r layout).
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
        local atomic = ctx.use("plugins/recipe").atomic
        local fs = ctx.fs
        local _spec = (function()
local function atomic_cmake(ver, sover)
    return ([[
cmake_minimum_required(VERSION 3.15)
project(libqhull VERSION @VER@ LANGUAGES C)
include(GNUInstallDirs)
include(CMakePackageConfigHelpers)

option(BUILD_STATIC_LIBS "Build static Qhull C libraries" ON)
option(BUILD_SHARED_LIBS "Build shared Qhull reentrant C library" OFF)

set(qhull_SOVERSION @SOVER@)
set(qhull_VERSION @VER@)

file(GLOB LIBQHULL_SRCS CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/src/libqhull/*.c")
file(GLOB LIBQHULL_HDRS CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/src/libqhull/*.h")
file(GLOB LIBQHULLR_SRCS CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/src/libqhull_r/*.c")
file(GLOB LIBQHULLR_HDRS CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/src/libqhull_r/*.h")

set(INSTALL_TARGETS)
if(BUILD_STATIC_LIBS)
    add_library(qhullstatic STATIC ${LIBQHULL_SRCS})
    target_include_directories(qhullstatic PUBLIC
        $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/src>
        $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>)
    set_target_properties(qhullstatic PROPERTIES VERSION ${qhull_VERSION} POSITION_INDEPENDENT_CODE ON)
    if(UNIX)
        target_link_libraries(qhullstatic PUBLIC m)
    endif()

    add_library(qhullstatic_r STATIC ${LIBQHULLR_SRCS})
    target_include_directories(qhullstatic_r PUBLIC
        $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/src>
        $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>)
    set_target_properties(qhullstatic_r PROPERTIES VERSION ${qhull_VERSION} POSITION_INDEPENDENT_CODE ON)
    if(UNIX)
        target_link_libraries(qhullstatic_r PUBLIC m)
    endif()
    list(APPEND INSTALL_TARGETS qhullstatic qhullstatic_r)
endif()

if(BUILD_SHARED_LIBS)
    add_library(qhull_r SHARED ${LIBQHULLR_SRCS})
    target_include_directories(qhull_r PUBLIC
        $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/src>
        $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>)
    set_target_properties(qhull_r PROPERTIES
        SOVERSION ${qhull_SOVERSION}
        VERSION ${qhull_VERSION}
        INSTALL_RPATH "${CMAKE_INSTALL_FULL_LIBDIR}"
        INSTALL_RPATH_USE_LINK_PATH TRUE)
    if(UNIX)
        target_link_libraries(qhull_r PUBLIC m)
    endif()
    list(APPEND INSTALL_TARGETS qhull_r)
endif()

install(TARGETS ${INSTALL_TARGETS} EXPORT QhullTargets
    ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
    INCLUDES DESTINATION ${CMAKE_INSTALL_INCLUDEDIR}
)
install(FILES ${LIBQHULL_HDRS} DESTINATION ${CMAKE_INSTALL_INCLUDEDIR}/libqhull)
install(FILES ${LIBQHULLR_HDRS} DESTINATION ${CMAKE_INSTALL_INCLUDEDIR}/libqhull_r)

# Export Qhull:: targets + QhullConfig.cmake + pkg-config files for downstream consumers.
install(EXPORT QhullTargets
    FILE QhullTargets.cmake
    NAMESPACE Qhull::
    DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/Qhull
)
file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/QhullConfig.cmake"
    "include(\"\${CMAKE_CURRENT_LIST_DIR}/QhullTargets.cmake\")\n")
write_basic_package_version_file(
    "${CMAKE_CURRENT_BINARY_DIR}/QhullConfigVersion.cmake"
    VERSION ${qhull_VERSION}
    COMPATIBILITY AnyNewerVersion
)
install(FILES
    "${CMAKE_CURRENT_BINARY_DIR}/QhullConfig.cmake"
    "${CMAKE_CURRENT_BINARY_DIR}/QhullConfigVersion.cmake"
    DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/Qhull
)

foreach(_t IN LISTS INSTALL_TARGETS)
    file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/${_t}.pc"
        "prefix=${CMAKE_INSTALL_PREFIX}\n"
        "libdir=\${prefix}/${CMAKE_INSTALL_LIBDIR}\n"
        "includedir=\${prefix}/${CMAKE_INSTALL_INCLUDEDIR}\n\n"
        "Name: ${_t}\n"
        "Description: Qhull computational geometry C library (${_t})\n"
        "Version: ${qhull_VERSION}\n"
        "Libs: -L\${libdir} -l${_t}\n"
        "Libs.private: -lm\n"
        "Cflags: -I\${includedir}\n")
    install(FILES "${CMAKE_CURRENT_BINARY_DIR}/${_t}.pc"
        DESTINATION ${CMAKE_INSTALL_LIBDIR}/pkgconfig)
endforeach()
]]):gsub("@VER@", ver):gsub("@SOVER@", sover)
end

return recipe.cmake {
    cmake = { defines = {} },
    pre_build = function(ctx)
        atomic.check_version_range("libqhull", ctx.version, "2020.0", "2020.99")
        local v = atomic.detect_version(ctx.src, "8.0.2", {
            cmake_patterns = {
                'set%(qhull_VERSION2%s+"([%d%.]+)"%)',
                'set%(qhull_VERSION%s+([%d%.]+)%)',
            },
            sover_patterns = { 'set%(qhull_SOVERSION%s+([%d%.]+)%)' },
        })
        fs.write(util.join(ctx.src, "CMakeLists.txt"), atomic_cmake(v.version, v.soversion))
    end,
    exports = function(ctx)
        local on = ctx.features and ctx.features.enabled or {}
        local libs = on["shared"] and { "qhull_r" } or { "qhullstatic_r", "qhullstatic" }
        return {
            includes = { ctx.prefix .. "/include" },
            libdirs = { ctx.prefix .. "/lib" },
            libs = libs,
            link_flags = { "-lm" },
            binaries = {},
        }
    end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
