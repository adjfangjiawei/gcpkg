-- chromium-mojo-core -- fine-grained atomic Chromium component (//mojo/core/embedder:embedder).
return {
    name = "chromium/mojo/core",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic Mojo Core message-pipe & shared-buffer engine",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/task" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//mojo/core/embedder:embedder",
            header_dirs = { "mojo/core" },
            lib_names = { "mojo_core_embedder" },
        })
    end,
}
