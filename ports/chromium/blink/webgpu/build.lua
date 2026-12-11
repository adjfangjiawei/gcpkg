-- chromium-blink-webgpu -- fine-grained atomic Chromium component (//third_party/blink/renderer/modules/webgpu:webgpu).
return {
    name = "chromium/blink/webgpu",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic WebGPU GPUDevice / WGSL compute & render module",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/blink/frame", "dawn--google/wire" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/modules/webgpu:webgpu",
            header_dirs = { "third_party/blink/renderer/modules/webgpu" },
            lib_names = { "blink_webgpu" },
        })
    end,
}
