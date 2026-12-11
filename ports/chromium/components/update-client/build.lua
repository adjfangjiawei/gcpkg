-- chromium-components-update-client -- fine-grained atomic Chromium component (//components/update_client:update_client).
return {
    name = "chromium/components/update-client",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/update_client: Omaha differential update protocol client",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/net/url-request", "chromium/components/crx-file" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/update_client:update_client",
            header_dirs = { "components/update_client" },
            lib_names = { "update_client" },
        })
    end,
}
