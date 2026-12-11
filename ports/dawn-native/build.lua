-- dawn-native -- atomic dawn component port (//src/dawn/native:native).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "dawn-native",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://dawn.googlesource.com/dawn",
    description = "Dawn WebGPU atomic native Vulkan/Metal/D3D12/OpenGL backend",
    source = { url = "https://codeload.github.com/google/dawn/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "gn", "ninja", "dawn-common", "dawn-tint", "vulkan-headers" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//src/dawn/native:native",
            header_dirs = { "include/dawn/native" },
            lib_names = { "dawn_native" },
        })
    end,
}
