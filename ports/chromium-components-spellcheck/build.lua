-- chromium-components-spellcheck -- fine-grained atomic Chromium component (//components/spellcheck:spellcheck).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-spellcheck",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/spellcheck: Hunspell dictionary & spellcheck engine",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-strings" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/spellcheck:spellcheck",
            header_dirs = { "components/spellcheck" },
            lib_names = { "spellcheck" },
        })
    end,
}
