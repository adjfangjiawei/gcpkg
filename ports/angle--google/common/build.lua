-- angle-common -- atomic angle component port (//:angle_common).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:angle_common",
            header_dirs = { "src/common" },
            lib_names = { "angle_common" },
        })
    end,
}
