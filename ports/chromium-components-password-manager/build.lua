-- chromium-components-password-manager -- fine-grained atomic Chromium component (//components/password_manager:password_manager).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-password-manager",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/password_manager: Password vault, generation, and leak detection",
    dependencies = { "chromium-src", "depot-tools", "chromium-sql", "chromium-components-os-crypt" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/password_manager:password_manager",
            header_dirs = { "components/password_manager" },
            lib_names = { "password_manager" },
        })
    end,
}
