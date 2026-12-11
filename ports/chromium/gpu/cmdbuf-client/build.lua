-- chromium-gpu-cmdbuf-client -- fine-grained atomic Chromium component (//gpu/command_buffer/client:client).
return {
    name = "chromium/gpu/cmdbuf-client",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium gpu atomic GLES2/Raster/WebGPU client command buffer",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/gpu/cmdbuf-common" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/command_buffer/client:client",
            header_dirs = { "gpu/command_buffer/client" },
            lib_names = { "gpu_cmdbuf_client" },
        })
    end,
}
