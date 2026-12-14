-- Pure build procedure for chromium/mojo/platform (//mojo/public/cpp/platform:platform; all static metadata lives in features.yaml).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//mojo/public/cpp/platform:platform",
            header_dirs = { "mojo/public/cpp/platform" },
            lib_names = { "mojo_cpp_platform" },
        })
    end,
}
