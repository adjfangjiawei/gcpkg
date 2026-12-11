-- chromium-components-security-state -- fine-grained atomic Chromium component (//components/security_state:security_state).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-security-state",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/security_state: TLS/mixed-content omnibox security level evaluator",
    dependencies = { "chromium-src", "depot-tools", "chromium-net-ssl" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/security_state:security_state",
            header_dirs = { "components/security_state" },
            lib_names = { "security_state" },
        })
    end,
}
