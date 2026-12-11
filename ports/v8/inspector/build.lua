-- v8-inspector -- atomic v8 component port (//src/inspector:inspector).
return {
    name = "v8/inspector",
    version = "13.2.152.36",
    license = "BSD-3-Clause",
    homepage = "https://v8.dev",
    description = "V8 atomic Chrome DevTools Protocol debugger & profiler",
    source = { url = "https://codeload.github.com/v8/v8/tar.gz/refs/tags/13.2.152.36", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "v8/libbase" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//src/inspector:inspector",
            header_dirs = { "include/v8-inspector.h" },
            lib_names = { "v8_inspector" },
        })
    end,
}
