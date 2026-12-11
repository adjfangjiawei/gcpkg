-- chromium-components-proxy-config -- fine-grained atomic Chromium component (//components/proxy_config:proxy_config).
return {
    name = "chromium/components/proxy-config",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/proxy_config: Managed proxy configuration pref service",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/net/proxy-resolution", "chromium/components/prefs" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/proxy_config:proxy_config",
            header_dirs = { "components/proxy_config" },
            lib_names = { "proxy_config" },
        })
    end,
}
