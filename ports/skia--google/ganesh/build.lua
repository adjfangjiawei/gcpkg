-- skia-ganesh -- atomic skia component port (//:skia).
return {
    name = "skia--google/ganesh",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Skia atomic Ganesh GPU renderer (OpenGL/Vulkan/Metal/D3D)",
    source = { url = "https://codeload.github.com/google/skia/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "skia--google/gpu" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:skia",
            header_dirs = { "include/gpu/ganesh" },
            lib_names = { "skia_ganesh" },
        })
    end,
}
