-- x265 3.4 -- gcpkg port definition.
-- Static HEVC encoder; CLI/shared library and optional host SDKs disabled.
-- License files are installed under share/doc/x265 by gcpkg.port_helpers.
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
        local helpers = ctx.use("plugins/recipe").helpers
        local fs = ctx.fs
        local _spec = (function()
return recipe.cmake {
    pre_build = function(ctx)
        local cmake_lists = util.join(ctx.src, "source", "CMakeLists.txt")
        assert(fs.isfile(cmake_lists), "x265 source/CMakeLists.txt is missing")
        local text = fs.read(cmake_lists)
        for _, r in ipairs({
            { "cmake_policy(SET CMP0025 OLD)", "cmake_policy(SET CMP0025 NEW)" },
            { "cmake_policy(SET CMP0054 OLD)", "cmake_policy(SET CMP0054 NEW)" },
        }) do
            local start, finish = text:find(r[1], 1, true)
            if start then
                text = text:sub(1, start - 1) .. r[2] .. text:sub(finish + 1)
            else
                assert(text:find(r[2], 1, true), "x265 policy is neither OLD nor NEW: " .. r[1])
            end
        end
        fs.write(cmake_lists, text)
    end,
    cmake = {
        generator = "Ninja",
        source = "source",
        defines = { CMAKE_INSTALL_LIBDIR = "lib", LIB_INSTALL_DIR = "lib" },
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include" },
        libdirs = { "@LIBDIR@" },
        libs = { "x265" },
        binaries = {},
        link_flags = { "-lstdc++", "-lm", "-lpthread", "-ldl" },
    },
    post_install = function(ctx) helpers.license(ctx, { "COPYING" }) end,
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
