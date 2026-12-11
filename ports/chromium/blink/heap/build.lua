-- chromium-blink-heap -- fine-grained atomic Chromium component (//third_party/blink/renderer/platform/heap:heap).
return {
    name = "chromium/blink/heap",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic Oilpan garbage-collected DOM heap",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/blink/wtf", "v8/cppgc" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/platform/heap:heap",
            header_dirs = { "third_party/blink/renderer/platform/heap" },
            lib_names = { "blink_heap" },
        })
    end,
}
