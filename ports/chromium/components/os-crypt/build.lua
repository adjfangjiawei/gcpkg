-- chromium-components-os-crypt -- fine-grained atomic Chromium component (//components/os_crypt:os_crypt).
return {
    name = "chromium/components/os-crypt",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/os_crypt: OS keychain / libsecret / DPAPI secret encryption",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/crypto" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/os_crypt:os_crypt",
            header_dirs = { "components/os_crypt" },
            lib_names = { "os_crypt" },
        })
    end,
}
