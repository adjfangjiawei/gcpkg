-- quiche-spdy -- atomic quiche component port (//quiche:spdy).
return {
    name = "quiche--google/spdy",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://github.com/google/quiche",
    description = "Chromium QUICHE atomic SPDY/HTTP2 header & stream layer",
    source = { url = "https://codeload.github.com/google/quiche/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "cmake--kitware[binary]", "ninja--ninja-build", "quiche--google/common", "quiche--google/http2" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//quiche:spdy",
            header_dirs = { "quiche/spdy" },
            lib_names = { "quiche_spdy" },
        })
    end,
}
