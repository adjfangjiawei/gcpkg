-- skia-ganesh -- atomic skia component port (//:skia).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "skia-ganesh",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://skia.org",
    description = "Skia atomic Ganesh GPU renderer (OpenGL/Vulkan/Metal/D3D)",
    source = { url = "https://codeload.github.com/google/skia/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "gn", "ninja", "skia-gpu" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//:skia",
            header_dirs = { "include/gpu/ganesh" },
            lib_names = { "skia_ganesh" },
        })
    end,
}
