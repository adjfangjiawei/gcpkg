-- Pure build procedure for chromium/ui/gl (//ui/gl:gl; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/gl:gl",
            header_dirs = { "ui/gl" },
            lib_names = { "gl_wrapper" },
        })
    end,
}
