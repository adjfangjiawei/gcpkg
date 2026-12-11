-- chromium-media-filters -- fine-grained atomic Chromium component (//media/filters:filters).
return {
    name = "chromium/media/filters",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium media atomic FFmpeg/dav1d/libvpx/Opus decoders & Demuxer",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/media/formats", "ffmpeg/avcodec", "ffmpeg/avformat", "dav1d--videolan", "libvpx--webmproject", "opus--xiph" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/filters:filters",
            header_dirs = { "media/filters" },
            lib_names = { "media_filters" },
        })
    end,
}
