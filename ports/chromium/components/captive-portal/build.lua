-- chromium-components-captive-portal -- fine-grained atomic Chromium component (//components/captive_portal:captive_portal).
return {
    name = "chromium/components/captive-portal",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/captive_portal: Wi-Fi captive portal probe detector",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/net/http" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/captive_portal:captive_portal",
            header_dirs = { "components/captive_portal" },
            lib_names = { "captive_portal" },
        })
    end,
}
