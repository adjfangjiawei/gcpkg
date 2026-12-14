-- GNU M4 Macro Processor (`ports/m4--gnu`).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        if ctx.mode == "external" then
            local ext = ctx.use("plugins/channels/external")
            return ext.bind_external(ctx, ctx.mode_def and ctx.mode_def.probe or {})
        elseif ctx.mode == "apt" then
            local ch = ctx.use("plugins/channels/apt")
            return ch.install(ctx, ctx.mode_def and ctx.mode_def.channel or {})
        end
        local recipe = ctx.use("plugins/recipe")
        local spec = recipe.define {
            kind = "autotools",
            autotools = { args = { "--disable-nls" } },
            exports = { binaries = { "@PREFIX@/bin" } },
        }
        return spec.build(ctx)
    end,
}
