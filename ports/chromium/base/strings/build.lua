-- chromium-base-strings -- fine-grained atomic Chromium component (//base:base).
return {
    name = "chromium/base/strings",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium base atomic string_util, utf_string_conversions, string_split",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/numerics", "double-conversion--google" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//base:base",
            header_dirs = { "base/strings" },
            lib_names = { "base_strings" },
        })
    end,
}
