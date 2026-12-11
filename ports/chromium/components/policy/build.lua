-- chromium-components-policy -- fine-grained atomic Chromium component (//components/policy:policy).
return {
    name = "chromium/components/policy",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/policy: Enterprise GPO/MDM/JSON browser policy engine",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/json", "chromium/components/prefs" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/policy:policy",
            header_dirs = { "components/policy" },
            lib_names = { "policy" },
        })
    end,
}
