-- quiche-common -- atomic quiche component port (//quiche:quiche_common).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//quiche:quiche_common",
            header_dirs = { "quiche/common" },
            lib_names = { "quiche_common" },
        })
    end,
}
