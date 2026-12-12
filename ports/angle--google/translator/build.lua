-- angle-translator -- atomic angle component port (//:translator).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:translator",
            header_dirs = { "include/GLSLANG" },
            lib_names = { "translator" },
        })
    end,
}
