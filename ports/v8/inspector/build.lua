-- v8-inspector -- atomic v8 component port (//src/inspector:inspector).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//src/inspector:inspector",
            header_dirs = { "include/v8-inspector.h" },
            lib_names = { "v8_inspector" },
        })
    end,
}
