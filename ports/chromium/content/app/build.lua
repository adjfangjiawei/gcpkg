-- chromium-content-app -- fine-grained atomic Chromium component (//content/app:app).
return {
    name = "chromium/content/app",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium content atomic ContentMain multi-process entry orchestrator",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/content/browser", "chromium/content/renderer", "chromium/content/gpu", "chromium/content/utility" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//content/app:app",
            header_dirs = { "content/app" },
            lib_names = { "content_app" },
        })
    end,
}
