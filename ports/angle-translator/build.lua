-- angle-translator -- atomic angle component port (//:translator).
local chromium = require("gcpkg.port").lib("chromium")
return {
    name = "angle-translator",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://angleproject.org",
    description = "ANGLE atomic ESSL/GLSL -> SPIR-V/HLSL/MSL shader translator",
    source = { url = "https://codeload.github.com/google/angle/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "gn", "ninja", "angle-common" },
    build = function(ctx)
        return chromium.build_gn_component(ctx, {
            gn_target = "//:translator",
            header_dirs = { "include/GLSLANG" },
            lib_names = { "translator" },
        })
    end,
}
