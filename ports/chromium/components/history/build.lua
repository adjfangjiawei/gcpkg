-- chromium-components-history -- fine-grained atomic Chromium component (//components/history:history).
return {
    name = "chromium/components/history",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/history: Browsing history SQLite index & full-text search",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/sql", "chromium/url" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/history:history",
            header_dirs = { "components/history" },
            lib_names = { "history" },
        })
    end,
}
