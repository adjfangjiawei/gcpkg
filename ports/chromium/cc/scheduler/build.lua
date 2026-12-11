-- chromium-cc-scheduler -- fine-grained atomic Chromium component (//cc/scheduler:scheduler).
return {
    name = "chromium/cc/scheduler",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium cc atomic BeginFrame / VSync frame scheduling state machine",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/cc/base" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//cc/scheduler:scheduler",
            header_dirs = { "cc/scheduler" },
            lib_names = { "cc_scheduler" },
        })
    end,
}
