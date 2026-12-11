-- chromium-media-formats -- fine-grained atomic Chromium component (//media/formats:formats).
return {
    name = "chromium/media/formats",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium media atomic MP4/WebM/MPEG-TS/H264/HEVC/AV1 bitstream parsers",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/media/base" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/formats:formats",
            header_dirs = { "media/formats" },
            lib_names = { "media_formats" },
        })
    end,
}
