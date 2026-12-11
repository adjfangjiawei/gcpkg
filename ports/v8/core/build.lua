-- v8-core -- atomic v8 component port (//:v8_monolith).
return {
    name = "v8/core",
    version = "13.2.152.36",
    license = "BSD-3-Clause",
    homepage = "https://v8.dev",
    description = "V8 atomic JavaScript/ECMAScript runtime engine",
    source = { url = "https://codeload.github.com/v8/v8/tar.gz/refs/tags/13.2.152.36", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "v8/libbase", "v8/libplatform", "v8/cppgc", "v8/compiler", "v8/inspector", "icu4c--unicode-org", "zlib--madler" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:v8_monolith",
            header_dirs = { "include" },
            lib_names = { "v8_monolith" },
        })
    end,
}
