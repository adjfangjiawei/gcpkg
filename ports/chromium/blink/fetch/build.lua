-- chromium-blink-fetch -- fine-grained atomic Chromium component (//third_party/blink/renderer/core/fetch:fetch).
return {
    name = "chromium/blink/fetch",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Blink atomic Fetch API, Request, Response, and ReadableStream",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/blink/network", "chromium/blink/frame" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//third_party/blink/renderer/core/fetch:fetch",
            header_dirs = { "third_party/blink/renderer/core/fetch" },
            lib_names = { "blink_fetch" },
        })
    end,
}
