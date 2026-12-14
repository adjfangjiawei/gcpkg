-- libconfig-c 1.7.3 -- atomic C configuration parser library (libconfig).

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
        local _spec = (function()
return recipe.cmake {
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
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
