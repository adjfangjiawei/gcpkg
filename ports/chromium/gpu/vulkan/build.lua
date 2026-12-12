-- Pure build procedure for chromium/gpu/vulkan (//gpu/vulkan:vulkan; all static metadata lives in features.yaml).
return {
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//gpu/vulkan:vulkan",
            header_dirs = { "gpu/vulkan" },
            lib_names = { "vulkan_wrapper" },
        })
    end,
}
