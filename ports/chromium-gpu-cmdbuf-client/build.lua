-- chromium-gpu-cmdbuf-client -- fine-grained atomic Chromium component (//gpu/command_buffer/client:client).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-gpu-cmdbuf-client",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium gpu atomic GLES2/Raster/WebGPU client command buffer",
    dependencies = { "chromium-src", "depot-tools", "chromium-gpu-cmdbuf-common" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/command_buffer/client:client",
            header_dirs = { "gpu/command_buffer/client" },
            lib_names = { "gpu_cmdbuf_client" },
        })
    end,
}
