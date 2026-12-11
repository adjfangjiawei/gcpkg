-- chromium-sandbox-policy -- fine-grained atomic Chromium component (//sandbox/policy:policy).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-sandbox-policy",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic process sandbox policy definitions",
    dependencies = { "chromium-src", "depot-tools", "chromium-sandbox-linux" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//sandbox/policy:policy",
            header_dirs = { "sandbox/policy" },
            lib_names = { "sandbox_policy" },
        })
    end,
}
