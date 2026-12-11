-- chromium-gpu-ipc-service -- fine-grained atomic Chromium component (//gpu/ipc/service:service).
return {
    name = "chromium/gpu/ipc-service",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium gpu atomic GpuChannelManager GPU process host",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/gpu/ipc-common", "chromium/gpu/cmdbuf-service" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/ipc/service:service",
            header_dirs = { "gpu/ipc/service" },
            lib_names = { "gpu_ipc_service" },
        })
    end,
}
