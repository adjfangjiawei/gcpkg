-- chromium-content-common -- fine-grained atomic Chromium component (//content/common:common).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-content-common",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium content atomic shared browser/renderer Mojo & frame types",
    dependencies = { "chromium-src", "depot-tools", "chromium-mojo-bindings", "chromium-net-base", "chromium-ui-events" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//content/common:common",
            header_dirs = { "content/common" },
            lib_names = { "content_common" },
        })
    end,
}
