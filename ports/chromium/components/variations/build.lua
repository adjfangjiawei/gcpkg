-- chromium-components-variations -- fine-grained atomic Chromium component (//components/variations:variations).
return {
    name = "chromium/components/variations",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic components/variations: Finch A/B experiment seed & field-trial engine",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/base/metrics", "protobuf--protocolbuffers/lite" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//components/variations:variations",
            header_dirs = { "components/variations" },
            lib_names = { "variations" },
        })
    end,
}
