-- dawn-proc -- atomic dawn component port (//src/dawn:proc).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "dawn-proc",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://dawn.googlesource.com/dawn",
    description = "Dawn WebGPU atomic C/C++ proc-table dispatch layer",
    source = { url = "https://codeload.github.com/google/dawn/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "gn", "ninja", "dawn-common" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//src/dawn:proc",
            header_dirs = { "include/dawn" },
            lib_names = { "dawn_proc" },
        })
    end,
}
