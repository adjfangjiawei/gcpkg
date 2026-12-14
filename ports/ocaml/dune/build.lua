-- ocaml/dune 3.25.0 -- Composable build system for OCaml projects.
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
return recipe.define {
    build = function(ctx)
        ctx.exec({ "ocaml", "boot/bootstrap.ml" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        ctx.exec({ "./_boot/dune.exe", "build", "dune.install", "--release", "--profile", "dune-bootstrap" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        ctx.exec({ "./_boot/dune.exe", "install", "--prefix=" .. ctx.prefix, "--libdir=" .. util.join(ctx.prefix, "lib"), "dune" }, { cwd = ctx.src, log = ctx.log, env = ctx.env })
        return { includes = {}, libdirs = { util.join(ctx.prefix, "lib") }, libs = {}, binaries = { util.join(ctx.prefix, "bin") } }
    end,
    exports = { binaries = { "@PREFIX@/bin" } },
}
        end)()
        if type(_spec) == "function" then return _spec(ctx) end
        if type(_spec) == "table" and type(_spec.build) == "function" then return _spec.build(ctx) end
        return _spec
    end,
}
