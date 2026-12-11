-- angle-translator -- atomic angle component port (//:translator).
return {
    name = "angle--google/translator",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://angleproject.org",
    description = "ANGLE atomic ESSL/GLSL -> SPIR-V/HLSL/MSL shader translator",
    source = { url = "https://codeload.github.com/google/angle/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "angle--google/common" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:translator",
            header_dirs = { "include/GLSLANG" },
            lib_names = { "translator" },
        })
    end,
}
