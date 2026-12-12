-- angle-glesv2 -- atomic angle component port (//:libGLESv2).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:libGLESv2",
            header_dirs = { "include/GLES2" },
            lib_names = { "GLESv2" },
        })
    end,
}
