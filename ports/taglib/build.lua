-- taglib 2.0.2 -- gcpkg port definition.
-- ZERO vendored 3rdparty/utfcpp download: strictly consumes canonical `ports/utfcpp--nemtrif`
-- and `ports/zlib--madler` from the Store!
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
        local _spec = (function()
return recipe.cmake {
    cmake = {
        defines = function(ctx)
            local t = {
                CMAKE_INSTALL_LIBDIR = "lib",
                CMAKE_FIND_PACKAGE_PREFER_CONFIG = "TRUE",
            }
            local prefixes = {}
            local z = ctx.dep("ports/zlib--madler") or ctx.dep("zlib")
            if z and z.prefix then
                t.ZLIB_ROOT = z.prefix
                prefixes[#prefixes + 1] = z.prefix
            end
            local utf = ctx.dep("ports/utfcpp--nemtrif") or ctx.dep("utfcpp")
            if utf and utf.prefix then
                t.utf8cpp_ROOT = utf.prefix
                prefixes[#prefixes + 1] = utf.prefix
            end
            if #prefixes > 0 then
                t.CMAKE_PREFIX_PATH = table.concat(prefixes, ";")
            end
            return t
        end,
        args = {},
    },
    exports = {
        includes = { "@PREFIX@/include", "@PREFIX@/include/taglib" },
        libdirs = { "@LIBDIR@" },
        libs = { "tag" },
        binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
