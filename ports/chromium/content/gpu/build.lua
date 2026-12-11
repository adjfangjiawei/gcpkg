-- chromium-content-gpu -- fine-grained atomic Chromium component (//content/gpu:gpu).
return {
    name = "chromium/content/gpu",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium content atomic GPU-process entry & Viz/ANGLE/Dawn host",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/content/child", "chromium/gpu/ipc-service", "chromium/viz/service" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//content/gpu:gpu",
            header_dirs = { "content/gpu" },
            lib_names = { "content_gpu" },
        })
    end,
}
