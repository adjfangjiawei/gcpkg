-- libzopfli 1.0.3 -- atomic pure-C Zopfli DEFLATE/gzip/zlib compression library.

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
        local _spec = (function()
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
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
