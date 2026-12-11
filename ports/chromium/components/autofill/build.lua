-- chromium-components-autofill -- fine-grained atomic Chromium component (//components/autofill:autofill).
return {
    name = "chromium/components/autofill",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/autofill: Autofill form detection, addresses, and credit-card filling",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/json", "chromium/sql" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/autofill:autofill",
            header_dirs = { "components/autofill" },
            lib_names = { "autofill" },
        })
    end,
}
