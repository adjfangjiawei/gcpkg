-- chromium-components-sessions -- fine-grained atomic Chromium component (//components/sessions:sessions).
return {
    name = "chromium/components/sessions",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/sessions: Tab & window session restore command log",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/pickle", "chromium/url" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/sessions:sessions",
            header_dirs = { "components/sessions" },
            lib_names = { "sessions" },
        })
    end,
}
