-- chromium-mojo-platform -- fine-grained atomic Chromium component (//mojo/public/cpp/platform:platform).
return {
    name = "chromium/mojo/platform",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic Mojo OS endpoint/channel transport",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/posix" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//mojo/public/cpp/platform:platform",
            header_dirs = { "mojo/public/cpp/platform" },
            lib_names = { "mojo_cpp_platform" },
        })
    end,
}
