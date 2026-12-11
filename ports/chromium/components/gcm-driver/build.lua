-- chromium-components-gcm-driver -- fine-grained atomic Chromium component (//components/gcm_driver:gcm_driver).
return {
    name = "chromium/components/gcm-driver",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/gcm_driver: Google Cloud Messaging / WebPush client",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/net/socket", "protobuf--protocolbuffers/lite" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/gcm_driver:gcm_driver",
            header_dirs = { "components/gcm_driver" },
            lib_names = { "gcm_driver" },
        })
    end,
}
