-- chromium-components-prefs -- fine-grained atomic Chromium component (//components/prefs:prefs).
return {
    name = "chromium/components/prefs",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/prefs: Hierarchical PrefService user/policy JSON store",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/json" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/prefs:prefs",
            header_dirs = { "components/prefs" },
            lib_names = { "prefs" },
        })
    end,
}
