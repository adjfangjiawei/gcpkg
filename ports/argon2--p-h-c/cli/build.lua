-- argon2-cli 20190702 -- atomic Argon2 command-line utility linking installed libargon2.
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
        local lib = assert(ctx.dep("argon2--p-h-c/lib"), "gcpkg: argon2-cli requires libargon2")
        local cmake = string.format([[
cmake_minimum_required(VERSION 3.16)
project(argon2_cli LANGUAGES C)
add_executable(argon2_bin src/run.c)
set_target_properties(argon2_bin PROPERTIES OUTPUT_NAME argon2)
target_include_directories(argon2_bin PRIVATE "%s/include" "${CMAKE_CURRENT_SOURCE_DIR}/src")
target_link_directories(argon2_bin PRIVATE "%s/lib")
target_link_libraries(argon2_bin PRIVATE -largon2 pthread)
install(TARGETS argon2_bin RUNTIME DESTINATION bin)
]], lib.prefix, lib.prefix)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { generator = "Ninja", defines = {} },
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
