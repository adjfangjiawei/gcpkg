-- chromium-content-child -- fine-grained atomic Chromium component (//content/child:child).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-content-child",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium content atomic shared child-process thread & resource runtime",
    dependencies = { "chromium-src", "depot-tools", "chromium-content-common", "chromium-blink-wtf" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//content/child:child",
            header_dirs = { "content/child" },
            lib_names = { "content_child" },
        })
    end,
}
