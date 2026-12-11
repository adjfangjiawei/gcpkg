-- chromium-blink-wtf -- fine-grained atomic Chromium component (//third_party/blink/renderer/platform/wtf:wtf).
return {
    name = "chromium/blink/wtf",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic WTF (Web Template Framework) AtomicString, Vector, HashMap",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/partition-alloc", "icu4c--unicode-org" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/platform/wtf:wtf",
            header_dirs = { "third_party/blink/renderer/platform/wtf" },
            lib_names = { "blink_wtf" },
        })
    end,
}
