-- chromium-components-certificate-transparency -- fine-grained atomic Chromium component (//components/certificate_transparency:certificate_transparency).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-certificate-transparency",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/certificate_transparency: Certificate Transparency SCT log verification",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-cert" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/certificate_transparency:certificate_transparency",
            header_dirs = { "components/certificate_transparency" },
            lib_names = { "certificate_transparency" },
        })
    end,
}
