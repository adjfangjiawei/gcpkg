-- angle-vulkan -- atomic angle component port (//src/libANGLE/renderer/vulkan:angle_vulkan_backend).
return {
    resolve_inputs = function(ctx)
        if ctx.has and ctx.has("plugins/recipe") then
            return ctx.use("plugins/recipe").resolve_inputs(ctx)
        end
    end,
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//src/libANGLE/renderer/vulkan:angle_vulkan_backend",
            header_dirs = { "src/libANGLE/renderer/vulkan" },
            lib_names = { "angle_vulkan_backend" },
        })
    end,
}
