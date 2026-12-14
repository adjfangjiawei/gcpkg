-- Pure build procedure for chromium/components/proxy-config (//components/proxy_config:proxy_config; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/proxy_config:proxy_config",
            header_dirs = { "components/proxy_config" },
            lib_names = { "proxy_config" },
        })
    end,
}
