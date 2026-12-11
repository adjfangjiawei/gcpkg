-- quiche-quic -- atomic quiche component port (//quiche:quic).
return {
    name = "quiche--google/quic",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://github.com/google/quiche",
    description = "Chromium QUICHE atomic QUIC & HTTP/3 transport protocol library",
    source = { url = "https://codeload.github.com/google/quiche/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "cmake--kitware[binary]", "ninja--ninja-build", "quiche--google/common", "quiche--google/http2", "boringssl--google/ssl" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//quiche:quic",
            header_dirs = { "quiche/quic" },
            lib_names = { "quiche_quic" },
        })
    end,
}
