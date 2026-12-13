-- GNU Bash (`ports/bash--gnu`) (Boundaries #12, #42).
return {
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
            autotools = {
                args = { "--without-bash-malloc", "--disable-nls" },
            },
            exports = { binaries = { "@PREFIX@/bin" } },
        }
        return spec.build(ctx)
    end,
}
