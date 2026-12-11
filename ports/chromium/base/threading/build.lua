-- chromium-base-threading -- fine-grained atomic Chromium component (//base:base).
return {
    name = "chromium/base/threading",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base atomic PlatformThread, Thread, SequenceChecker",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/synchronization" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:base",
            header_dirs = { "base/threading" },
            lib_names = { "base_threading" },
        })
    end,
}
