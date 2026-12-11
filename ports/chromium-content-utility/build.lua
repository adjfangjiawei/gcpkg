-- chromium-content-utility -- fine-grained atomic Chromium component (//content/utility:utility).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-content-utility",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium content atomic sandboxed utility-process service host",
    dependencies = { "chromium-src", "depot-tools", "chromium-content-child", "chromium-services-network" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//content/utility:utility",
            header_dirs = { "content/utility" },
            lib_names = { "content_utility" },
        })
    end,
}
