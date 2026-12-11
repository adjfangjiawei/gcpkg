-- chromium-sql -- fine-grained atomic Chromium component (//sql:sql).
return {
    name = "chromium/sql",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic hardened SQLite database wrapper & recovery",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/files", "sqlite3--sqlite" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//sql:sql",
            header_dirs = { "sql" },
            lib_names = { "sql" },
        })
    end,
}
