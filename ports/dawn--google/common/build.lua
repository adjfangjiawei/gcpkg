-- dawn-common -- atomic dawn component port (//src/dawn/common:common).
return {
    name = "dawn--google/common",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://dawn.googlesource.com/dawn",
    description = "Dawn WebGPU atomic common utilities and platform layer",
    source = { url = "https://codeload.github.com/google/dawn/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "abseil" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//src/dawn/common:common",
            header_dirs = { "src/dawn/common" },
            lib_names = { "dawn_common" },
        })
    end,
}
