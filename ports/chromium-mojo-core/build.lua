-- chromium-mojo-core -- fine-grained atomic Chromium component (//mojo/core/embedder:embedder).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-mojo-core",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic Mojo Core message-pipe & shared-buffer engine",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-task" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//mojo/core/embedder:embedder",
            header_dirs = { "mojo/core" },
            lib_names = { "mojo_core_embedder" },
        })
    end,
}
