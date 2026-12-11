-- chromium-crypto -- fine-grained atomic Chromium component (//crypto:crypto).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-crypto",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic crypto wrappers (SHA2, HMAC, AES-GCM, ECDSA, HKDF)",
    dependencies = { "chromium-src", "depot-tools", "chromium-base-memory", "boringssl-crypto" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//crypto:crypto",
            header_dirs = { "crypto" },
            lib_names = { "crcrypto" },
        })
    end,
}
