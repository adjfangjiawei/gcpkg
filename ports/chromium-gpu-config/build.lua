-- chromium-gpu-config -- fine-grained atomic Chromium component (//gpu/config:config).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-gpu-config",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium gpu atomic GPUInfo, blocklist, driver bug workarounds",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-json" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/config:config",
            header_dirs = { "gpu/config" },
            lib_names = { "gpu_config" },
        })
    end,
}
