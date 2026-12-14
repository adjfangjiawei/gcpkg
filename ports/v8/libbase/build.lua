-- v8-libbase -- atomic v8 component port (//:v8_libbase).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:v8_libbase",
            header_dirs = { "src/base" },
            lib_names = { "v8_libbase" },
        })
    end,
}
