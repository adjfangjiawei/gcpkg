-- quiche-balsa -- atomic quiche component port (//quiche:balsa).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//quiche:balsa",
            header_dirs = { "quiche/balsa" },
            lib_names = { "quiche_balsa" },
        })
    end,
}
