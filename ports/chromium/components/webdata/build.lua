-- chromium-components-webdata -- fine-grained atomic Chromium component (//components/webdata:webdata).
return {
    name = "chromium/components/webdata",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/webdata: Shared SQLite WebDatabase backend for autofill/tokens",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/sql" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/webdata:webdata",
            header_dirs = { "components/webdata" },
            lib_names = { "webdata" },
        })
    end,
}
