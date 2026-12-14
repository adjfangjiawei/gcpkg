-- cmark-cli 0.31.1 -- atomic CommonMark CLI converter linking installed libcmark.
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
        local lib = assert(ctx.dep("cmark--commonmark/lib"), "missing libcmark")
        local cmake = string.format([[
cmake_minimum_required(VERSION 3.16)
project(cmark_cli LANGUAGES C)
add_executable(cmark_bin src/main.c)
set_target_properties(cmark_bin PROPERTIES OUTPUT_NAME cmark)
target_include_directories(cmark_bin PRIVATE "%s/include" "${CMAKE_CURRENT_SOURCE_DIR}/src")
target_link_directories(cmark_bin PRIVATE "%s/lib")
target_link_libraries(cmark_bin PRIVATE -lcmark)
install(TARGETS cmark_bin RUNTIME DESTINATION bin)
]], lib.prefix, lib.prefix)
        fs.write(util.join(ctx.src, "CMakeLists.txt"), cmake)
    end,
    cmake = { generator = "Ninja", defines = {} },
    exports = { includes = {}, libdirs = {}, libs = {}, binaries = { "@PREFIX@/bin" } },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
