-- Pure build procedure for chromium/services/proxy-resolver (//services/proxy_resolver:proxy_resolver; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/proxy_resolver:proxy_resolver",
            header_dirs = { "services/proxy_resolver" },
            lib_names = { "service_proxy_resolver" },
        })
    end,
}
