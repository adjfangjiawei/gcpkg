-- chromium-components-language -- fine-grained atomic Chromium component (//components/language:language).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-language",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/language: CLD3 / Accept-Language user language model",
    dependencies = { "chromium-src", "depot-tools", "chromium-components-prefs" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/language:language",
            header_dirs = { "components/language" },
            lib_names = { "language" },
        })
    end,
}
