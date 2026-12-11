-- chromium-media-midi -- fine-grained atomic Chromium component (//media/midi:midi).
return {
    name = "chromium/media/midi",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium media atomic WebMIDI hardware interface",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/task", "alsa-lib--alsa-project" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/midi:midi",
            header_dirs = { "media/midi" },
            lib_names = { "midi" },
        })
    end,
}
