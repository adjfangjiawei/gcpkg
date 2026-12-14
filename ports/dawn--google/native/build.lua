-- dawn-native -- atomic dawn component port (//src/dawn/native:native).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//src/dawn/native:native",
            header_dirs = { "include/dawn/native" },
            lib_names = { "dawn_native" },
        })
    end,
}
