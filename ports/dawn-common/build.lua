-- dawn-common -- atomic dawn component port (//src/dawn/common:common).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "dawn-common",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://dawn.googlesource.com/dawn",
    description = "Dawn WebGPU atomic common utilities and platform layer",
    source = { url = "https://codeload.github.com/google/dawn/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "gn", "ninja", "abseil" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//src/dawn/common:common",
            header_dirs = { "src/dawn/common" },
            lib_names = { "dawn_common" },
        })
    end,
}
