-- Linux Bubblewrap Sandbox CLI (`ports/bubblewrap`) (Boundary #69).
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
            kind = "meson",
            meson = { args = { "-Dselinux=disabled", "-Dman=disabled", "-Dtests=false" } },
            exports = { binaries = { "@PREFIX@/bin" } },
        }
        return spec.build(ctx)
    end,
}
