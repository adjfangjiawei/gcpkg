-- chromium-base-debug -- fine-grained atomic Chromium component (//base:base).
return {
    name = "chromium/base/debug",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base atomic StackTrace, CrashKey, Profiler",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/logging" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:base",
            header_dirs = { "base/debug" },
            lib_names = { "base_debug" },
        })
    end,
}
