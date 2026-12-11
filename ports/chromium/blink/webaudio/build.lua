-- chromium-blink-webaudio -- fine-grained atomic Chromium component (//third_party/blink/renderer/modules/webaudio:webaudio).
return {
    name = "chromium/blink/webaudio",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic Web Audio API node graph & AudioWorklet module",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/blink/frame", "chromium/media/audio" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/modules/webaudio:webaudio",
            header_dirs = { "third_party/blink/renderer/modules/webaudio" },
            lib_names = { "blink_webaudio" },
        })
    end,
}
