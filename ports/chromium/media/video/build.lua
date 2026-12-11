-- chromium-media-video -- fine-grained atomic Chromium component (//media/video:video).
return {
    name = "chromium/media/video",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium media atomic hardware VideoDecodeAccelerator & GpuVideoEncode",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/media/base", "chromium/gpu/ipc-client" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/video:video",
            header_dirs = { "media/video" },
            lib_names = { "media_video" },
        })
    end,
}
