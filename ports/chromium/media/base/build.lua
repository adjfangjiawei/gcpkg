-- chromium-media-base -- fine-grained atomic Chromium component (//media/base:base).
return {
    name = "chromium/media/base",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium media atomic AudioBus, VideoFrame, DecoderBuffer, Pipeline",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/task", "chromium/ui/gfx/geometry" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//media/base:base",
            header_dirs = { "media/base" },
            lib_names = { "media_base" },
        })
    end,
}
