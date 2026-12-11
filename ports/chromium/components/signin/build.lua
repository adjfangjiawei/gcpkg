-- chromium-components-signin -- fine-grained atomic Chromium component (//components/signin:signin).
return {
    name = "chromium/components/signin",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/signin: OAuth2 IdentityManager & token service",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/net/url-request", "chromium/components/prefs" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/signin:signin",
            header_dirs = { "components/signin" },
            lib_names = { "signin" },
        })
    end,
}
