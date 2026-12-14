-- quiche-http2 -- atomic quiche component port (//quiche:http2).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//quiche:http2",
            header_dirs = { "quiche/http2" },
            lib_names = { "quiche_http2" },
        })
    end,
}
