-- quiche-http2 -- atomic quiche component port (//quiche:http2).
return {
    name = "quiche--google/http2",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://github.com/google/quiche",
    description = "Chromium QUICHE atomic HTTP/2 HPACK & frame codec library",
    source = { url = "https://codeload.github.com/google/quiche/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "cmake--kitware[binary]", "ninja--ninja-build", "quiche--google/common" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//quiche:http2",
            header_dirs = { "quiche/http2" },
            lib_names = { "quiche_http2" },
        })
    end,
}
