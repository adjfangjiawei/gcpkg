-- chromium-base-task -- fine-grained atomic Chromium component (//base:base).
return {
    name = "chromium/base/task",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base atomic ThreadPool, SequencedTaskRunner, PostTask",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/threading" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:base",
            header_dirs = { "base/task" },
            lib_names = { "base_task" },
        })
    end,
}
