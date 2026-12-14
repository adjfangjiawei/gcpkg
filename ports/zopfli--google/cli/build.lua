-- zopfli-cli 1.0.3 -- atomic Zopfli & ZopfliPNG CLI tools (links store libzopfli + libzopflipng).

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
        local _spec = (function()
return recipe.cmake {
    pre_build = function(ctx)
        local d_z = atomic.find_dep(ctx, "zopfli--google/libzopfli")
        local d_p = atomic.find_dep(ctx, "zopfli--google/libzopflipng")
        local cm = string.format([[
cmake_minimum_required(VERSION 3.10)
project(zopfli-cli VERSION 1.0.3 LANGUAGES C CXX)
include(GNUInstallDirs)

find_library(ZOPFLI_LIB NAMES zopfli PATHS "%s/lib" NO_DEFAULT_PATH REQUIRED)
find_library(ZOPFLIPNG_LIB NAMES zopflipng PATHS "%s/lib" NO_DEFAULT_PATH REQUIRED)

add_executable(zopfli src/zopfli/zopfli_bin.c)
target_include_directories(zopfli PRIVATE src/zopfli)
target_link_libraries(zopfli PRIVATE "${ZOPFLI_LIB}")
if(UNIX AND NOT (BEOS OR HAIKU))
    target_link_libraries(zopfli PRIVATE m)
endif()

add_executable(zopflipng src/zopflipng/zopflipng_bin.cc)
target_include_directories(zopflipng PRIVATE src/zopflipng)
target_link_libraries(zopflipng PRIVATE "${ZOPFLIPNG_LIB}" "${ZOPFLI_LIB}")
if(UNIX AND NOT (BEOS OR HAIKU))
    target_link_libraries(zopflipng PRIVATE m)
endif()

install(TARGETS zopfli zopflipng RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
]], d_z.prefix, d_p.prefix)
        gcpkg.fs.write(ctx.src .. "/CMakeLists.txt", cm)
    end,
    cmake = { defines = {} },
    exports = {
        includes = {},
        libdirs = {},
        libs = {},
        binaries = { "@PREFIX@/bin" },
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
