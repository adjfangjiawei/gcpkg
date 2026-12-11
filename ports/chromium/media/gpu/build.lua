-- chromium-media-gpu -- fine-grained atomic Chromium component (//media/gpu:gpu).
return {
    name = "chromium/media/gpu",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium media atomic VA-API/V4L2/NVDEC hardware video codec engines",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/media/video", "chromium/gpu/cmdbuf-service" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/gpu:gpu",
            header_dirs = { "media/gpu" },
            lib_names = { "media_gpu" },
        })
    end,
}
