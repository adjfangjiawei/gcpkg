-- chromium-media-cdm -- fine-grained atomic Chromium component (//media/cdm:cdm).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-media-cdm",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium media atomic Encrypted Media Extensions (EME/ClearKey/CDM)",
    dependencies = { "chromium-src", "depot-tools", "chromium-media-base", "chromium-crypto" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/cdm:cdm",
            header_dirs = { "media/cdm" },
            lib_names = { "media_cdm" },
        })
    end,
}
