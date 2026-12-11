-- chromium-cc-mojo-embedder -- fine-grained atomic Chromium component (//cc/mojo_embedder:mojo_embedder).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-cc-mojo-embedder",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium cc atomic AsyncLayerTreeFrameSink Mojo bridge",
    dependencies = { "chromium-src", "depot-tools", "chromium-cc-trees", "chromium-mojo-bindings" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/mojo_embedder:mojo_embedder",
            header_dirs = { "cc/mojo_embedder" },
            lib_names = { "cc_mojo_embedder" },
        })
    end,
}
