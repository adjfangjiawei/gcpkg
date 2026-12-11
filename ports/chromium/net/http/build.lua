-- chromium-net-http -- fine-grained atomic Chromium component (//net:net).
return {
    name = "chromium/net/http",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic HTTP transaction, cache, auth, and HSTS engine",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/net/socket", "chromium/net/cookies", "chromium/net/filter" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/http" },
            lib_names = { "net_http" },
        })
    end,
}
