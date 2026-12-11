-- chromium-base-posix -- fine-grained atomic Chromium component (//base:base).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-base-posix",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base atomic POSIX file-descriptor & Eintr helpers",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-files" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:base",
            header_dirs = { "base/posix" },
            lib_names = { "base_posix" },
        })
    end,
}
