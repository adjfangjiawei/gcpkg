-- chromium-components-gcm-driver -- fine-grained atomic Chromium component (//components/gcm_driver:gcm_driver).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-gcm-driver",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/gcm_driver: Google Cloud Messaging / WebPush client",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-socket", "protobuf-lite" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/gcm_driver:gcm_driver",
            header_dirs = { "components/gcm_driver" },
            lib_names = { "gcm_driver" },
        })
    end,
}
