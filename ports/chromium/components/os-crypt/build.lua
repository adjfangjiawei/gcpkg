-- Pure build procedure for chromium/components/os-crypt (//components/os_crypt:os_crypt; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/os_crypt:os_crypt",
            header_dirs = { "components/os_crypt" },
            lib_names = { "os_crypt" },
        })
    end,
}
