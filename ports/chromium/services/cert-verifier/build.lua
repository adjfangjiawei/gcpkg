-- Pure build procedure for chromium/services/cert-verifier (//services/cert_verifier:cert_verifier; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/cert_verifier:cert_verifier",
            header_dirs = { "services/cert_verifier" },
            lib_names = { "service_cert_verifier" },
        })
    end,
}
