-- chromium-ui-views -- fine-grained atomic Chromium component (//ui/views:views).
return {
    name = "chromium/ui/views",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/views atomic desktop widget/layout/control toolkit",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/ui/aura", "chromium/ui/base", "chromium/ui/native-theme" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/views:views",
            header_dirs = { "ui/views" },
            lib_names = { "views" },
        })
    end,
}
