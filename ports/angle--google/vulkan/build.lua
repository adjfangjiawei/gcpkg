-- angle-vulkan -- atomic angle component port (//src/libANGLE/renderer/vulkan:angle_vulkan_backend).
return {
    name = "angle--google/vulkan",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://angleproject.org",
    description = "ANGLE atomic Vulkan renderer backend",
    source = { url = "https://codeload.github.com/google/angle/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "angle--google/common", "angle--google/translator", "vulkan--khronosgroup/headers" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//src/libANGLE/renderer/vulkan:angle_vulkan_backend",
            header_dirs = { "src/libANGLE/renderer/vulkan" },
            lib_names = { "angle_vulkan_backend" },
        })
    end,
}
