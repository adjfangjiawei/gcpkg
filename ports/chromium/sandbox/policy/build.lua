-- chromium-sandbox-policy -- fine-grained atomic Chromium component (//sandbox/policy:policy).
return {
    name = "chromium/sandbox/policy",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic process sandbox policy definitions",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/sandbox/linux" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//sandbox/policy:policy",
            header_dirs = { "sandbox/policy" },
            lib_names = { "sandbox_policy" },
        })
    end,
}
