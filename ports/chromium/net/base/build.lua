-- chromium-net-base -- fine-grained atomic Chromium component (//net:net).
return {
    name = "chromium/net/base",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic network addresses, IOBuffer, IsolationInfo, NetError",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/task", "chromium/url", "chromium/crypto" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/base" },
            lib_names = { "net_base" },
        })
    end,
}
