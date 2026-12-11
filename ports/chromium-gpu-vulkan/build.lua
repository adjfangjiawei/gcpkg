-- chromium-gpu-vulkan -- fine-grained atomic Chromium component (//gpu/vulkan:vulkan).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-gpu-vulkan",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium gpu atomic Vulkan device, queue, and swapchain wrapper",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-logging", "vulkan-headers" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/vulkan:vulkan",
            header_dirs = { "gpu/vulkan" },
            lib_names = { "vulkan_wrapper" },
        })
    end,
}
