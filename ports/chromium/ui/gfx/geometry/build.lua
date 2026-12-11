-- chromium-gfx-geometry -- fine-grained atomic Chromium component (//ui/gfx/geometry:geometry).
return {
    name = "chromium/ui/gfx/geometry",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium ui/gfx atomic Point, Size, Rect, Transform, Vector3dF, Quaternion",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/numerics" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ui/gfx/geometry:geometry",
            header_dirs = { "ui/gfx/geometry" },
            lib_names = { "geometry" },
        })
    end,
}
