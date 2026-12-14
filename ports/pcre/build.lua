-- pcre 8.45 -- gcpkg port definition.
-- Legacy PCRE (complements the existing pcre2 port).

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
        -- CMake >= 4.0 removed CMP0026 OLD policy; remove the legacy policy line.
        local cm = util.join(ctx.src, "CMakeLists.txt")
        local text = fs.read(cm)
        if text then
            local patched = text:gsub("CMAKE_POLICY%(%s*SET%s+CMP0026%s+OLD%s*%)", "# CMP0026 OLD removed for CMake 4+")
            if patched ~= text then fs.write(cm, patched) end
        end
    end,
    exports = {
      includes = {
        "@PREFIX@/include",
      },
      libdirs = {
        "@LIBDIR@",
      },
      libs = {
        "pcre",
      },
      binaries = {},
    },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
