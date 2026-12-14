-- GNU Compiler Collection (`ports/gcc--gnu`) (Boundary #12 & #31).
-- Pure Tier-2 software port projecting ONLY explicitly declared gcc/g++/binutils thin wrappers (ZERO `/usr/bin` leak!).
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
        end
        local ch = ctx.use("plugins/channels/apt")
        return ch.install(ctx, ctx.mode_def and ctx.mode_def.channel or {})
    end,
}
