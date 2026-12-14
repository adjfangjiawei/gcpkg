-- quiche-ohttp -- atomic quiche component port (//quiche:oblivious_http).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//quiche:oblivious_http",
            header_dirs = { "quiche/oblivious_http" },
            lib_names = { "quiche_ohttp" },
        })
    end,
}
