-- chromium-cc-base -- fine-grained atomic Chromium component (//cc/base:base).
return {
    name = "chromium/cc/base",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium cc atomic math, region, tiling, and rolling-time utilities",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/ui/gfx/geometry" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/base:base",
            header_dirs = { "cc/base" },
            lib_names = { "cc_base" },
        })
    end,
}
