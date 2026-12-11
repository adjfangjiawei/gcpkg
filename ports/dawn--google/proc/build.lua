-- dawn-proc -- atomic dawn component port (//src/dawn:proc).
return {
    name = "dawn--google/proc",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://dawn.googlesource.com/dawn",
    description = "Dawn WebGPU atomic C/C++ proc-table dispatch layer",
    source = { url = "https://codeload.github.com/google/dawn/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build", "dawn--google/common" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//src/dawn:proc",
            header_dirs = { "include/dawn" },
            lib_names = { "dawn_proc" },
        })
    end,
}
