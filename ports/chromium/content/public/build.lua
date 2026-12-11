-- chromium-content-public -- fine-grained atomic Chromium component (//content/public/common:common).
return {
    name = "chromium/content/public",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium content atomic embedder public C++ API headers",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/content/common" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//content/public/common:common",
            header_dirs = { "content/public" },
            lib_names = { "content_public" },
        })
    end,
}
