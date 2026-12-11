-- chromium-media-muxers -- fine-grained atomic Chromium component (//media/muxers:muxers).
return {
    name = "chromium/media/muxers",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium media atomic WebM & MP4 MediaRecorder muxers",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/media/formats" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/muxers:muxers",
            header_dirs = { "media/muxers" },
            lib_names = { "media_muxers" },
        })
    end,
}
