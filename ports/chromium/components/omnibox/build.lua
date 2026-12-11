-- chromium-components-omnibox -- fine-grained atomic Chromium component (//components/omnibox:omnibox).
return {
    name = "chromium/components/omnibox",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/omnibox: URL bar autocomplete providers & ranking engine",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/url", "chromium/components/history" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/omnibox:omnibox",
            header_dirs = { "components/omnibox" },
            lib_names = { "omnibox" },
        })
    end,
}
