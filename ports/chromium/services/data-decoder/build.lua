-- chromium-services-data-decoder -- fine-grained atomic Chromium component (//services/data_decoder:data_decoder).
return {
    name = "chromium/services/data-decoder",
    version = "main",
    license = "BSD-3-Clause",
    homepage = "https://www.chromium.org",
    description = "Chromium atomic services/data_decoder: Sandboxed JSON/XML/CBOR/Image/Gzip safe decoder service",
    dependencies = { "chromium/build-rules", "chromium/src", "chromium/depot-tools", "chromium/ui/gfx/codec", "chromium/mojo/bindings" },
    build = function(ctx)
        local chromium = ctx.load_rule("chromium/build-rules", "chromium")
        return chromium.build_gn_component(ctx, {
            gn_target = "//services/data_decoder:data_decoder",
            header_dirs = { "services/data_decoder" },
            lib_names = { "service_data_decoder" },
        })
    end,
}
