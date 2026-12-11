-- chromium-base-files -- fine-grained atomic Chromium component (//base:base).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-base-files",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base atomic FilePath, File, FileEnumerator, MemoryMappedFile",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-strings", "chromium-base-time" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:base",
            header_dirs = { "base/files" },
            lib_names = { "base_files" },
        })
    end,
}
