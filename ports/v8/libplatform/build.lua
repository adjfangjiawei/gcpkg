-- v8-libplatform -- atomic v8 component port (//:v8_libplatform).
return {
    name = "v8/libplatform",
    version = "13.2.152.36",
    license = "BSD-3-Clause",
    homepage = "https://v8.dev",
    description = "V8 atomic default worker-pool & task-runner platform",
    source = { url = "https://codeload.github.com/v8/v8/tar.gz/refs/tags/13.2.152.36", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "v8/libbase" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:v8_libplatform",
            header_dirs = { "include/libplatform" },
            lib_names = { "v8_libplatform" },
        })
    end,
}
