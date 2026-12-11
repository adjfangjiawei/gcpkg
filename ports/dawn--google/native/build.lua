-- dawn-native -- atomic dawn component port (//src/dawn/native:native).
return {
    name = "dawn--google/native",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://dawn.googlesource.com/dawn",
    description = "Dawn WebGPU atomic native Vulkan/Metal/D3D12/OpenGL backend",
    source = { url = "https://codeload.github.com/google/dawn/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "dawn--google/common", "dawn--google/tint", "vulkan--khronosgroup/headers" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//src/dawn/native:native",
            header_dirs = { "include/dawn/native" },
            lib_names = { "dawn_native" },
        })
    end,
}
