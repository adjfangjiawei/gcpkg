-- chromium-mojo-base -- fine-grained atomic Chromium component (//mojo/public/cpp/base:base).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-mojo-base",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic Mojo typemaps for base::Time, FilePath, Value, BigBuffer",
    dependencies = { "chromium-src", "depot-tools", "chromium-mojo-system" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//mojo/public/cpp/base:base",
            header_dirs = { "mojo/public/cpp/base" },
            lib_names = { "mojo_base_lib" },
        })
    end,
}
