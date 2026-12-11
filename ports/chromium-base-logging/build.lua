-- chromium-base-logging -- fine-grained atomic Chromium component (//base:base).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-base-logging",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base atomic CHECK/DCHECK/LOG diagnostics",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-strings" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:base",
            header_dirs = { "base" },
            lib_names = { "base_logging" },
        })
    end,
}
