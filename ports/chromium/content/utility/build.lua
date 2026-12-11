-- chromium-content-utility -- fine-grained atomic Chromium component (//content/utility:utility).
return {
    name = "chromium/content/utility",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium content atomic sandboxed utility-process service host",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/content/child", "chromium/services/network" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//content/utility:utility",
            header_dirs = { "content/utility" },
            lib_names = { "content_utility" },
        })
    end,
}
