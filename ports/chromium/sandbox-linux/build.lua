-- chromium-sandbox-linux -- fine-grained atomic Chromium component (//sandbox/linux:sandbox).
return {
    name = "chromium/sandbox-linux",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic Linux seccomp-bpf, namespace, and suid sandbox",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/posix" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//sandbox/linux:sandbox",
            header_dirs = { "sandbox/linux" },
            lib_names = { "sandbox_linux" },
        })
    end,
}
