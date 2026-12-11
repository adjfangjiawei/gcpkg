-- chromium-components-infobars -- fine-grained atomic Chromium component (//components/infobars:infobars).
return {
    name = "chromium/components/infobars",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/infobars: Browser infobar notification banner manager",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/logging" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/infobars:infobars",
            header_dirs = { "components/infobars" },
            lib_names = { "infobars" },
        })
    end,
}
