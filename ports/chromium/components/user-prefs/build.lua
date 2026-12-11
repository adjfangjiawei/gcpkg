-- chromium-components-user-prefs -- fine-grained atomic Chromium component (//components/user_prefs:user_prefs).
return {
    name = "chromium/components/user-prefs",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/user_prefs: Per-profile PrefService attachment helper",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/components/prefs" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/user_prefs:user_prefs",
            header_dirs = { "components/user_prefs" },
            lib_names = { "user_prefs" },
        })
    end,
}
