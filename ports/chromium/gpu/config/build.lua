-- chromium-gpu-config -- fine-grained atomic Chromium component (//gpu/config:config).
return {
    name = "chromium/gpu/config",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium gpu atomic GPUInfo, blocklist, driver bug workarounds",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/json" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/config:config",
            header_dirs = { "gpu/config" },
            lib_names = { "gpu_config" },
        })
    end,
}
