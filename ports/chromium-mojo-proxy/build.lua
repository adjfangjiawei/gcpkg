-- chromium-mojo-proxy -- fine-grained atomic Chromium component (//mojo/proxy:mojo_proxy).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-mojo-proxy",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic Mojo legacy/ipcz process proxy",
    dependencies = { "chromium-src", "depot-tools", "chromium-mojo-core" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//mojo/proxy:mojo_proxy",
            header_dirs = { "mojo/proxy" },
            lib_names = { "mojo_proxy" },
        })
    end,
}
