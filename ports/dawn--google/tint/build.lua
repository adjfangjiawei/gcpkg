-- dawn-tint -- atomic dawn component port (//src/tint:libtint).
return {
    name = "dawn--google/tint",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://dawn.googlesource.com/dawn",
    description = "Dawn atomic Tint WGSL <-> SPIR-V/HLSL/MSL/GLSL shader compiler",
    source = { url = "https://codeload.github.com/google/dawn/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "dawn--google/common", "spirv-headers--khronosgroup" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//src/tint:libtint",
            header_dirs = { "include/tint" },
            lib_names = { "tint" },
        })
    end,
}
