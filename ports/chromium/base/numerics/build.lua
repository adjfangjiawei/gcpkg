-- chromium-base-numerics -- fine-grained atomic Chromium component (//base/numerics:base_numerics).
return {
    name = "chromium/base/numerics",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base atomic safe checked/clamped arithmetic library",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//base/numerics:base_numerics",
            header_dirs = { "base/numerics" },
            lib_names = { "base_numerics" },
        })
    end,
}
