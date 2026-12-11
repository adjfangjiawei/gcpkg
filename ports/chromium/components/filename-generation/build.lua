-- chromium-components-filename-generation -- fine-grained atomic Chromium component (//components/filename_generation:filename_generation).
return {
    name = "chromium/components/filename-generation",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/filename_generation: Safe cross-platform download filename sanitizer",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/files", "chromium/url" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/filename_generation:filename_generation",
            header_dirs = { "components/filename_generation" },
            lib_names = { "filename_generation" },
        })
    end,
}
