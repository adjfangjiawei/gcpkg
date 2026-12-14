-- dawn-proc -- atomic dawn component port (//src/dawn:proc).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//src/dawn:proc",
            header_dirs = { "include/dawn" },
            lib_names = { "dawn_proc" },
        })
    end,
}
