-- chromium-blink-webgl -- fine-grained atomic Chromium component (//third_party/blink/renderer/modules/webgl:webgl).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "chromium-blink-webgl",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic WebGL 1.0 / WebGL 2.0 3D canvas module",
    dependencies = { "chromium-src", "depot-tools", "chromium-blink-frame", "chromium-gpu-cmdbuf-client" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/modules/webgl:webgl",
            header_dirs = { "third_party/blink/renderer/modules/webgl" },
            lib_names = { "blink_webgl" },
        })
    end,
}
