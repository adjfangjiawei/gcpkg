-- libargon2 20190702 -- atomic Argon2 password-hashing C library (no CLI binary).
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
    pre_build = function(ctx)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), [[
cmake_minimum_required(VERSION 3.16)
project(argon2 LANGUAGES C)
option(BUILD_SHARED_LIBS "Build shared libargon2" OFF)
option(ARGON2_NO_THREADS "Disable POSIX threads in libargon2" OFF)
option(ARGON2_USE_REF "Use portable reference backend instead of SIMD opt.c" OFF)
set(ARGON2_SRCS
  src/argon2.c
  src/core.c
  src/blake2/blake2b.c
  src/thread.c
  src/encoding.c
)
if(ARGON2_USE_REF)
  list(APPEND ARGON2_SRCS src/ref.c)
else()
  list(APPEND ARGON2_SRCS src/opt.c)
endif()
add_library(argon2 ${ARGON2_SRCS})
target_include_directories(argon2 PUBLIC
  "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>"
  "$<INSTALL_INTERFACE:include>"
)
target_include_directories(argon2 PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/src")
if(ARGON2_NO_THREADS)
  target_compile_definitions(argon2 PUBLIC ARGON2_NO_THREADS)
else()
  target_link_libraries(argon2 PUBLIC pthread)
endif()
install(TARGETS argon2 ARCHIVE DESTINATION lib LIBRARY DESTINATION lib)
install(FILES include/argon2.h DESTINATION include)
]])
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "argon2" },
        link_flags = { "-lpthread" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
