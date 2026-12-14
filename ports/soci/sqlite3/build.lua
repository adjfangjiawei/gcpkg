-- soci-sqlite3 4.0.3 -- atomic SOCI SQLite3 backend linking soci-core + gcpkg sqlite3.
-- Uses a lean self-contained atomic CMakeLists.txt (compatible with SOCI 4.x).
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
        atomic.check_version_range("soci-sqlite3", vinfo.version, "4.0.0", "5.0.0")
        local core = assert(atomic.find_dep(ctx, "soci/core"), "soci-sqlite3 requires soci-core")
        local sq = assert(atomic.find_dep(ctx, "sqlite3--sqlite"), "soci-sqlite3 requires sqlite3")

        local function findLib(prefix, base)
            for _, d in ipairs({ "lib", "lib64" }) do
                local dir = util.join(prefix, d)
                if fs.isdir(dir) then
                    for _, ext in ipairs({ ".so", ".a", ".dylib" }) do
                        local p = util.join(dir, "lib" .. base .. ext)
                        if fs.isfile(p) then return p, dir end
                    end
                end
            end
            error("soci-sqlite3: lib" .. base .. " not found in " .. prefix)
        end

        local coreLib, coreLibDir = findLib(core.prefix, "soci_core")
        local sqLib, sqLibDir = findLib(sq.prefix, "sqlite3")

        local srcDir = util.join(ctx.src, "src", "backends", "sqlite3")
        local srcs = atomic.collect_files(srcDir, { "%.cpp$" })
        assert(#srcs > 0, "soci-sqlite3: no backend sources found")
        local srcLines = {}
        for _, f in ipairs(srcs) do
            srcLines[#srcLines + 1] = '    "' .. f .. '"'
        end

        local cml = string.format([[
cmake_minimum_required(VERSION 3.16)
project(soci-sqlite3 VERSION %s LANGUAGES CXX)

include(GNUInstallDirs)
include(CMakePackageConfigHelpers)

add_library(soci_sqlite3
%s
)
set_target_properties(soci_sqlite3 PROPERTIES
    VERSION ${PROJECT_VERSION}
    SOVERSION ${PROJECT_VERSION_MAJOR}.${PROJECT_VERSION_MINOR}
    CXX_STANDARD 11
    CXX_STANDARD_REQUIRED ON
    INSTALL_RPATH "%s;%s"
)
target_include_directories(soci_sqlite3
    PRIVATE
        "%s"
        "%s"
        "${CMAKE_CURRENT_SOURCE_DIR}/include"
        "${CMAKE_CURRENT_SOURCE_DIR}/include/private"
    INTERFACE
        $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
)
target_link_libraries(soci_sqlite3 PUBLIC "%s" "%s" dl pthread)

install(TARGETS soci_sqlite3
    EXPORT SociSqlite3Targets
    ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)
install(FILES include/soci/sqlite3/soci-sqlite3.h
    DESTINATION ${CMAKE_INSTALL_INCLUDEDIR}/soci/sqlite3
)
install(EXPORT SociSqlite3Targets
    FILE SociSqlite3Targets.cmake
    NAMESPACE SOCI::
    DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/SociSqlite3
)
file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/SociSqlite3Config.cmake"
    "include(\"${CMAKE_CURRENT_LIST_DIR}/SociSqlite3Targets.cmake\")\n")
write_basic_package_version_file(
    "${CMAKE_CURRENT_BINARY_DIR}/SociSqlite3ConfigVersion.cmake"
    VERSION ${PROJECT_VERSION}
    COMPATIBILITY SameMajorVersion
)
install(FILES
    "${CMAKE_CURRENT_BINARY_DIR}/SociSqlite3Config.cmake"
    "${CMAKE_CURRENT_BINARY_DIR}/SociSqlite3ConfigVersion.cmake"
    DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/SociSqlite3
)
]], vinfo.version, table.concat(srcLines, "\n"), coreLibDir, sqLibDir,
    util.join(core.prefix, "include"), util.join(sq.prefix, "include"),
    coreLib, sqLib)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cml)
    end,
    post_install = function(ctx)
        atomic.write_pkgconfig {
            prefix = ctx.prefix,
            name = "soci-sqlite3",
            version = ctx.version,
            description = "SOCI SQLite3 database backend",
            libs = { "soci_sqlite3" },
            requires = { "sqlite3" },
        }
    end,
    cmake = { defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "soci_sqlite3" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
