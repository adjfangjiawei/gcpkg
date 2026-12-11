-- chromium-components-filename-generation -- fine-grained atomic Chromium component (//components/filename_generation:filename_generation).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-filename-generation",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/filename_generation: Safe cross-platform download filename sanitizer",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-files", "chromium-url" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/filename_generation:filename_generation",
            header_dirs = { "components/filename_generation" },
            lib_names = { "filename_generation" },
        })
    end,
}
