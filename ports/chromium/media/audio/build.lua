-- chromium-media-audio -- fine-grained atomic Chromium component (//media/audio:audio).
return {
    name = "chromium/media/audio",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium media atomic ALSA/PulseAudio/CoreAudio/WASAPI audio I/O",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/media/base", "alsa-lib--alsa-project" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/audio:audio",
            header_dirs = { "media/audio" },
            lib_names = { "media_audio" },
        })
    end,
}
