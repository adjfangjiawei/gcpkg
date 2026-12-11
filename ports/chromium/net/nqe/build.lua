-- chromium-net-nqe -- fine-grained atomic Chromium component (//net:net).
return {
    name = "chromium/net/nqe",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium net atomic Network Quality Estimator (RTT/throughput)",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/net/base" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//net:net",
            header_dirs = { "net/nqe" },
            lib_names = { "net_nqe" },
        })
    end,
}
