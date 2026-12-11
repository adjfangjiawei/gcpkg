-- angle-common -- atomic angle component port (//:angle_common).
return {
    name = "angle--google/common",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://angleproject.org",
    description = "ANGLE atomic common utilities and math primitives",
    source = { url = "https://codeload.github.com/google/angle/tar.gz/refs/heads/main", strip = 1 },
    dependencies = { "chromium/build-rules", "gn--timniederhausen", "ninja--ninja-build" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//:angle_common",
            header_dirs = { "src/common" },
            lib_names = { "angle_common" },
        })
    end,
}
