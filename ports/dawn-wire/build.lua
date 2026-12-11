-- dawn-wire -- atomic dawn component port (//src/dawn/wire:wire).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "dawn-wire",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://dawn.googlesource.com/dawn",
    description = "Dawn WebGPU atomic client-server wire serialization protocol",
    source = { url = "https://codeload.github.com/google/dawn/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "gn", "ninja", "dawn-common" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//src/dawn/wire:wire",
            header_dirs = { "include/dawn/wire" },
            lib_names = { "dawn_wire" },
        })
    end,
}
