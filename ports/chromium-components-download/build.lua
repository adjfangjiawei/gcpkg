-- chromium-components-download -- fine-grained atomic Chromium component (//components/download:download).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-download",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/download: Resumable parallel HTTP download manager",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-url-request", "chromium-sql" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/download:download",
            header_dirs = { "components/download" },
            lib_names = { "download" },
        })
    end,
}
