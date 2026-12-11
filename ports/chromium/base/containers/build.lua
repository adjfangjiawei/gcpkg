-- chromium-base-containers -- fine-grained atomic Chromium component (//base:base).
return {
    name = "chromium/base/containers",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base atomic flat_map, span, circular_deque, small_map",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/numerics" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:base",
            header_dirs = { "base/containers" },
            lib_names = { "base_containers" },
        })
    end,
}
