-- chromium-media-midi -- fine-grained atomic Chromium component (//media/midi:midi).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-media-midi",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium media atomic WebMIDI hardware interface",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-task", "alsa-lib" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/midi:midi",
            header_dirs = { "media/midi" },
            lib_names = { "midi" },
        })
    end,
}
