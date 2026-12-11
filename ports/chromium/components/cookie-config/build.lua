-- chromium-components-cookie-config -- fine-grained atomic Chromium component (//components/cookie_config:cookie_config).
return {
    name = "chromium/components/cookie-config",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/cookie_config: OS-encrypted cookie database store config",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/net/cookies" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/cookie_config:cookie_config",
            header_dirs = { "components/cookie_config" },
            lib_names = { "cookie_config" },
        })
    end,
}
