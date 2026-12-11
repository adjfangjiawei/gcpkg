-- chromium-sql -- fine-grained atomic Chromium component (//sql:sql).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-sql",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic hardened SQLite database wrapper & recovery",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-files", "sqlite3" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//sql:sql",
            header_dirs = { "sql" },
            lib_names = { "sql" },
        })
    end,
}
