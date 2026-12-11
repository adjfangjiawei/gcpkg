-- dawn-wire -- atomic dawn component port (//src/dawn/wire:wire).
return {
    name = "dawn--google/wire",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://dawn.googlesource.com/dawn",
    description = "Dawn WebGPU atomic client-server wire serialization protocol",
    source = { url = "https://codeload.github.com/google/dawn/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "dawn--google/common" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//src/dawn/wire:wire",
            header_dirs = { "include/dawn/wire" },
            lib_names = { "dawn_wire" },
        })
    end,
}
