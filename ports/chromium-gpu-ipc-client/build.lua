-- chromium-gpu-ipc-client -- fine-grained atomic Chromium component (//gpu/ipc/client:client).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-gpu-ipc-client",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium gpu atomic GpuChannelHost client proxy",
    dependencies = { "chromium-src", "depot-tools", "chromium-gpu-ipc-common", "chromium-gpu-cmdbuf-client" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/ipc/client:client",
            header_dirs = { "gpu/ipc/client" },
            lib_names = { "gpu_ipc_client" },
        })
    end,
}
