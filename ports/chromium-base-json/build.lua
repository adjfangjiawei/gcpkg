-- chromium-base-json -- fine-grained atomic Chromium component (//base:base).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-base-json",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base atomic JSONReader, JSONWriter, base::Value",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-strings", "chromium-base-containers" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:base",
            header_dirs = { "base/json" },
            lib_names = { "base_json" },
        })
    end,
}
