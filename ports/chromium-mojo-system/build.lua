-- chromium-mojo-system -- fine-grained atomic Chromium component (//mojo/public/cpp/system:system).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-mojo-system",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic Mojo C++ handle/trap/watcher system API",
    dependencies = { "chromium-src", "depot-tools", "chromium-mojo-core" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//mojo/public/cpp/system:system",
            header_dirs = { "mojo/public/cpp/system" },
            lib_names = { "mojo_public_system_cpp" },
        })
    end,
}
