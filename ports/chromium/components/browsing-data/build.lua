-- chromium-components-browsing-data -- fine-grained atomic Chromium component (//components/browsing_data:browsing_data).
return {
    name = "chromium/components/browsing-data",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/browsing_data: Browsing history/cookie/cache deletion engine",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/task" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/browsing_data:browsing_data",
            header_dirs = { "components/browsing_data" },
            lib_names = { "browsing_data" },
        })
    end,
}
