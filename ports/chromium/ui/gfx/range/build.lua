-- chromium-gfx-range -- fine-grained atomic Chromium component (//ui/gfx/range:range).
return {
    name = "chromium/ui/gfx/range",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/gfx atomic text selection Range",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/numerics" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/gfx/range:range",
            header_dirs = { "ui/gfx/range" },
            lib_names = { "range" },
        })
    end,
}
