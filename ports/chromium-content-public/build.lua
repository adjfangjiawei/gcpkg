-- chromium-content-public -- fine-grained atomic Chromium component (//content/public/common:common).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-content-public",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium content atomic embedder public C++ API headers",
    dependencies = { "chromium-src", "depot-tools", "chromium-content-common" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//content/public/common:common",
            header_dirs = { "content/public" },
            lib_names = { "content_public" },
        })
    end,
}
