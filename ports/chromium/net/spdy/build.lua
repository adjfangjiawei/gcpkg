-- chromium-net-spdy -- fine-grained atomic Chromium component (//net:net).
return {
    name = "chromium/net/spdy",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic HTTP/2 multiplexed session manager",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/net/http", "quiche--google/spdy" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/spdy" },
            lib_names = { "net_spdy" },
        })
    end,
}
