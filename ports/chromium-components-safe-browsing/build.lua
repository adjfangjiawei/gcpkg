-- chromium-components-safe-browsing -- fine-grained atomic Chromium component (//components/safe_browsing:safe_browsing).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-components-safe-browsing",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/safe_browsing: Phishing & malware hash-prefix URL protection",
    dependencies = { "chromium-src", "depot-tools", "chromium-url", "protobuf-lite" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/safe_browsing:safe_browsing",
            header_dirs = { "components/safe_browsing" },
            lib_names = { "safe_browsing" },
        })
    end,
}
