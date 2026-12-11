-- chromium-ipc -- fine-grained atomic Chromium component (//ipc:ipc).
return {
    name = "chromium/ipc",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic legacy IPC channel & param traits",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/pickle", "chromium/mojo/bindings" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//ipc:ipc",
            header_dirs = { "ipc" },
            lib_names = { "ipc" },
        })
    end,
}
