-- libconfig-c 1.7.3 -- atomic C configuration parser library (libconfig).

local recipe = require("gcpkg.recipe")
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

return recipe.cmake {
    name = "libconfig-c--hyperrealm",
    version = "1.7.3",
    license = "LGPL-2.1",
    homepage = "https://hyperrealm.github.io/libconfig/",
    description = "Structured configuration file parser (atomic C library)",
    source = {
        url = "https://codeload.github.com/hyperrealm/libconfig/tar.gz/refs/tags/v1.7.3",
        sha256 = "68757e37c567fd026330c8a8449aa5f9cac08a642f213f2687186b903bd7e94e",
        strip = 1,
    },
    dependencies = {},
    cmake = {
        defines = {},
        args = {},
    },
    pre_build = function(ctx)
        -- Restrict upstream CMake to the C target only; C++ bindings live in libconfig-cpp.
        local cm = util.join(ctx.src, "lib", "CMakeLists.txt")
        local text = fs.read(cm)
        if text and text:find("add_library%(%${libname}%+%+", 1, false) then
            local patched = [[
set(libinc libconfig.h)
set(libsrc
    grammar.h parsectx.h scanctx.h scanner.h win32/stdint.h
    strbuf.h strvec.h util.h wincompat.h
    grammar.c libconfig.c scanctx.c scanner.c strbuf.c strvec.c util.c wincompat.c)
if(MSVC)
    set(libname "libconfig")
else()
    set(libname "config")
endif()
add_library(${libname} ${libsrc} ${libinc})
set_target_properties(${libname} PROPERTIES
    LINKER_LANGUAGE C
    SOVERSION "${libconfig_VERSION_MAJOR}"
    VERSION "${libconfig_VERSION}"
    DEFINE_SYMBOL LIBCONFIG_EXPORTS
    PUBLIC_HEADER "${libinc}")
if(NOT BUILD_SHARED_LIBS)
    target_compile_definitions(${libname} PUBLIC LIBCONFIG_STATIC)
endif()
if(WIN32)
    target_link_libraries(${libname} shlwapi)
endif()
target_include_directories(${libname} PUBLIC "$<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>")
install(TARGETS ${libname}
    EXPORT libconfigTargets
    ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
    PUBLIC_HEADER DESTINATION ${CMAKE_INSTALL_INCLUDEDIR})
]]
            fs.write(cm, patched)
        end
    end,
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "config" },
        binaries = {},
    },
}
