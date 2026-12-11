-- chromium-components-payments -- fine-grained atomic Chromium component (//components/payments:payments).
return {
    name = "chromium/components/payments",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/payments: W3C Payment Request & autofill payment core",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/url", "chromium/components/autofill" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/payments:payments",
            header_dirs = { "components/payments" },
            lib_names = { "payments" },
        })
    end,
}
