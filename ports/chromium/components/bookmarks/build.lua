-- chromium-components-bookmarks -- fine-grained atomic Chromium component (//components/bookmarks:bookmarks).
return {
    name = "chromium/components/bookmarks",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/bookmarks: Bookmarks tree model and JSON persistence",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/json", "chromium/url" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/bookmarks:bookmarks",
            header_dirs = { "components/bookmarks" },
            lib_names = { "bookmarks" },
        })
    end,
}
