-- chromium-content-browser -- fine-grained atomic Chromium component (//content/browser:browser).
return {
    name = "chromium/content/browser",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium content atomic Browser process (Navigation, SiteIsolation, WebContents)",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/content/public", "chromium/services/network", "chromium/storage-browser", "chromium/ui/aura", "chromium/sandbox-policy" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//content/browser:browser",
            header_dirs = { "content/browser" },
            lib_names = { "content_browser" },
        })
    end,
}
