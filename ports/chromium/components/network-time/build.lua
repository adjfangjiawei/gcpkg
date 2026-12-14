-- Pure build procedure for chromium/components/network-time (//components/network_time:network_time; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/network_time:network_time",
            header_dirs = { "components/network_time" },
            lib_names = { "network_time" },
        })
    end,
}
