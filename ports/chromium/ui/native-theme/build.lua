-- Pure build procedure for chromium/ui/native-theme (//ui/native_theme:native_theme; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/native_theme:native_theme",
            header_dirs = { "ui/native_theme" },
            lib_names = { "native_theme" },
        })
    end,
}
