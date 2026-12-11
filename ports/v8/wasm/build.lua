-- v8-wasm -- atomic v8 component port (//:v8_base_without_compiler).
return {
    name = "v8/wasm",
    version = "13.2.152.36",
    license = "BSD-3-Clause",
    homepage = "https://v8.dev",
    description = "V8 atomic WebAssembly Liftoff/TurboFan execution engine",
    source = { url = "https://codeload.github.com/v8/v8/tar.gz/refs/tags/13.2.152.36", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "v8/libbase", "v8/libplatform" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:v8_base_without_compiler",
            header_dirs = { "src/wasm" },
            lib_names = { "v8_wasm" },
        })
    end,
}
