-- chromium-components-optimization-guide -- fine-grained atomic Chromium component (//components/optimization_guide:optimization_guide).
return {
    name = "chromium/components/optimization-guide",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/optimization_guide: On-device ML model & page optimization hints",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "protobuf--protocolbuffers/lite", "chromium/base/task" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/optimization_guide:optimization_guide",
            header_dirs = { "components/optimization_guide" },
            lib_names = { "optimization_guide" },
        })
    end,
}
