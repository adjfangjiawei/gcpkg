-- chromium-components-crash -- fine-grained atomic Chromium component (//components/crash:crash).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-crash",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/crash: Chromium Crashpad integration & minidump uploader",
    dependencies = { "chromium-src", "depot-tools", "crashpad" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/crash:crash",
            header_dirs = { "components/crash" },
            lib_names = { "crash" },
        })
    end,
}
