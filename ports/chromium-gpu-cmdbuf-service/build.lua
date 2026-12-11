-- chromium-gpu-cmdbuf-service -- fine-grained atomic Chromium component (//gpu/command_buffer/service:service).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-gpu-cmdbuf-service",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium gpu atomic SharedImage, RasterDecoder, WebGPUDecoder service",
    dependencies = { "chromium-src", "depot-tools", "chromium-gpu-cmdbuf-common", "chromium-ui-gl", "skia-ganesh", "dawn-native" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/command_buffer/service:service",
            header_dirs = { "gpu/command_buffer/service" },
            lib_names = { "gpu_cmdbuf_service" },
        })
    end,
}
