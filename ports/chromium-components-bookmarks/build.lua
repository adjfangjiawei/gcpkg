-- chromium-components-bookmarks -- fine-grained atomic Chromium component (//components/bookmarks:bookmarks).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-bookmarks",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/bookmarks: Bookmarks tree model and JSON persistence",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-json", "chromium-url" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/bookmarks:bookmarks",
            header_dirs = { "components/bookmarks" },
            lib_names = { "bookmarks" },
        })
    end,
}
