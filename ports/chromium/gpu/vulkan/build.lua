-- chromium-gpu-vulkan -- fine-grained atomic Chromium component (//gpu/vulkan:vulkan).
return {
    name = "chromium/gpu/vulkan",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium gpu atomic Vulkan device, queue, and swapchain wrapper",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/logging", "vulkan-headers--khronosgroup" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/vulkan:vulkan",
            header_dirs = { "gpu/vulkan" },
            lib_names = { "vulkan_wrapper" },
        })
    end,
}
