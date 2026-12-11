-- v8-libbase -- atomic v8 component port (//:v8_libbase).
return {
    name = "v8/libbase",
    version = "13.2.152.36",
    license = "BSD-3-Clause",
    homepage = "https://v8.dev",
    description = "V8 atomic libbase OS/platform/threading/memory primitives",
    source = { url = "https://codeload.github.com/v8/v8/tar.gz/refs/tags/13.2.152.36", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:v8_libbase",
            header_dirs = { "src/base" },
            lib_names = { "v8_libbase" },
        })
    end,
}
