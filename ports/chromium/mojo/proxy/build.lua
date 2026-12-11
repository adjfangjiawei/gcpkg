-- chromium-mojo-proxy -- fine-grained atomic Chromium component (//mojo/proxy:mojo_proxy).
return {
    name = "chromium/mojo/proxy",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic Mojo legacy/ipcz process proxy",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/mojo/core" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//mojo/proxy:mojo_proxy",
            header_dirs = { "mojo/proxy" },
            lib_names = { "mojo_proxy" },
        })
    end,
}
