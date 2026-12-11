-- chromium-base-process -- fine-grained atomic Chromium component (//base:base).
return {
    name = "chromium/base/process",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base atomic Process, LaunchProcess, ProcessMetrics",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/files", "chromium/base/time" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:base",
            header_dirs = { "base/process" },
            lib_names = { "base_process" },
        })
    end,
}
