-- chromium-mojo-bindings -- fine-grained atomic Chromium component (//mojo/public/cpp/bindings:bindings).
return {
    name = "chromium/mojo/bindings",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic Mojo C++ Remote/Receiver/PendingRemote IPC bindings",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/mojo/system" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//mojo/public/cpp/bindings:bindings",
            header_dirs = { "mojo/public/cpp/bindings" },
            lib_names = { "mojo_public_bindings" },
        })
    end,
}
