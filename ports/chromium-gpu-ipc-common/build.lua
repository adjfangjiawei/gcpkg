-- chromium-gpu-ipc-common -- fine-grained atomic Chromium component (//gpu/ipc/common:common).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-gpu-ipc-common",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium gpu atomic GpuChannel & SharedImage Mojo structs",
    dependencies = { "chromium-src", "depot-tools", "chromium-gpu-cmdbuf-common", "chromium-mojo-bindings" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/ipc/common:common",
            header_dirs = { "gpu/ipc/common" },
            lib_names = { "gpu_ipc_common" },
        })
    end,
}
