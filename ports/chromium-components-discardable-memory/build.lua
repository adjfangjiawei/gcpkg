-- chromium-components-discardable-memory -- fine-grained atomic Chromium component (//components/discardable_memory:discardable_memory).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-discardable-memory",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/discardable_memory: Cross-process purgeable shared memory allocator",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-memory" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/discardable_memory:discardable_memory",
            header_dirs = { "components/discardable_memory" },
            lib_names = { "discardable_memory" },
        })
    end,
}
