-- chromium-gpu-ipc-service -- fine-grained atomic Chromium component (//gpu/ipc/service:service).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-gpu-ipc-service",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium gpu atomic GpuChannelManager GPU process host",
    dependencies = { "chromium-src", "depot-tools", "chromium-gpu-ipc-common", "chromium-gpu-cmdbuf-service" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/ipc/service:service",
            header_dirs = { "gpu/ipc/service" },
            lib_names = { "gpu_ipc_service" },
        })
    end,
}
