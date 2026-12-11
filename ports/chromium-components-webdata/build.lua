-- chromium-components-webdata -- fine-grained atomic Chromium component (//components/webdata:webdata).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-webdata",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/webdata: Shared SQLite WebDatabase backend for autofill/tokens",
    dependencies = { "chromium-src", "depot-tools", "chromium-sql" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/webdata:webdata",
            header_dirs = { "components/webdata" },
            lib_names = { "webdata" },
        })
    end,
}
