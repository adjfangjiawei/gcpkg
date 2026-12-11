-- quiche-balsa -- atomic quiche component port (//quiche:balsa).
return {
    name = "quiche--google/balsa",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://github.com/google/quiche",
    description = "Chromium QUICHE atomic Balsa HTTP/1.1 zero-copy parser",
    source = { url = "https://codeload.github.com/google/quiche/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "cmake--kitware[binary]", "ninja--ninja-build", "quiche--google/common" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//quiche:balsa",
            header_dirs = { "quiche/balsa" },
            lib_names = { "quiche_balsa" },
        })
    end,
}
