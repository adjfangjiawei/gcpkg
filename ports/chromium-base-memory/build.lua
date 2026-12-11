-- chromium-base-memory -- fine-grained atomic Chromium component (//base:base).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-base-memory",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base atomic raw_ptr (MiraclePtr), scoped_refptr, WeakPtr",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-partition-alloc" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:base",
            header_dirs = { "base/memory" },
            lib_names = { "base_memory" },
        })
    end,
}
