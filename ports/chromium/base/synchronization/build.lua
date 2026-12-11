-- chromium-base-synchronization -- fine-grained atomic Chromium component (//base:base).
return {
    name = "chromium/base/synchronization",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base atomic Lock, WaitableEvent, ConditionVariable, AtomicFlag",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/logging", "chromium/base/time" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:base",
            header_dirs = { "base/synchronization" },
            lib_names = { "base_sync" },
        })
    end,
}
