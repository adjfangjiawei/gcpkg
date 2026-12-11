-- chromium-base-json -- fine-grained atomic Chromium component (//base:base).
return {
    name = "chromium/base/json",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base atomic JSONReader, JSONWriter, base::Value",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/strings", "chromium/base/containers" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:base",
            header_dirs = { "base/json" },
            lib_names = { "base_json" },
        })
    end,
}
