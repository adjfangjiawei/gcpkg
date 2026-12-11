-- v8-cppgc -- atomic v8 component port (//:cppgc).
return {
    name = "v8/cppgc",
    version = "13.2.152.36",
    license = "BSD-3-Clause",
    homepage = "https://v8.dev",
    description = "V8 atomic Oilpan (cppgc) C++ tracing garbage collector library",
    source = { url = "https://codeload.github.com/v8/v8/tar.gz/refs/tags/13.2.152.36", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "v8/libbase", "v8/libplatform" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:cppgc",
            header_dirs = { "include/cppgc" },
            lib_names = { "cppgc" },
        })
    end,
}
